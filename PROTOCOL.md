# RateCue Remote: protocol

**The contract between the helper and a handset**

This is version 0. It may change freely until the first handset build. The [specification](SPECIFICATION.md) says what the product must do, and this page says what passes between the helper and a handset to do it.

**What has been run.** All of it, on Dec 21, 2026, between the helper and `remotectl` on one Mac: every request and event in milestone M2, and in M3 the encrypted connection, finding the helper by Bonjour, and pairing by the link and by the typed code, over that Mac's own network address. No second device has connected yet, and no handset app exists.

The helper's tests and the app's tests both read the example messages in [`Protocol/fixtures/`](Protocol/fixtures), so that the two sides cannot drift apart unnoticed. The requests there must be read by the helper, and the replies and events there are compared with what the helper writes.

## 1. Shape

- **One connection per handset:** a WebSocket over TLS to the helper that names the subprotocol `ratecue-remote.v0`. The helper refuses a connection that does not name it, and one that carries an `Origin`, as a web page in a browser does. [Section 2](#2-finding-the-helper-and-the-connection) has the rest.
- **Messages are JSON objects** in text frames, UTF-8. Every message has a `type`.
- **A request** from the handset carries an `id`, an integer the handset chooses. The helper answers each request with one **reply** that carries the same `id` and `ok`, true or false.
- **An event** is sent by the helper unasked and carries no `id`.
- **Unknown fields are ignored** by both sides, and so is an unknown event. A field may be added without a new version. Removing a field, or changing what one means, takes a new version and a new subprotocol name.
- **Times** are ISO 8601 in UTC with milliseconds. **Durations and positions** are seconds as numbers.
- **A request is 16 KB at most.** The helper serves eight connections at most.
- **Forty requests in two seconds at most** from one connection. One that sends more is answered `badRequest` and closed: a remote sends a handful, and one that sends without end is broken.

## 2. Finding the helper, and the connection

The helper advertises itself on the local network with Bonjour.

| | |
| --- | --- |
| Service type | `_ratecue-remote._tcp` |
| Name | The helper's name, by default the Mac's name |
| Port | 47826 unless the helper was started with another |
| `v` | The highest protocol version the helper speaks, `0` |
| `id` | The first 16 hexadecimal digits of the SHA-256 of the helper's certificate |

A paired handset connects only to a helper whose `id` matches the certificate it recorded, and then checks the whole certificate. The helper's address may change from day to day. Its certificate does not, so the handset finds the helper by `id` each time and keeps the address from pairing only as a fallback.

**The connection** is a WebSocket over TLS, to `wss://<address>:<port>/`.

- **TLS 1.2 at least.** TLS 1.3 is used when the handset has it.
- **The helper's certificate is its own,** signed by nobody: a P-256 key, made on the helper's Mac the first time it runs, good for ten years. No authority vouches for it and its name means nothing. A handset knows it by one thing, the SHA-256 of the certificate in DER, as 64 lowercase hexadecimal digits, and accepts no other.
- **The handset names the subprotocol** in `Sec-WebSocket-Protocol: ratecue-remote.v0` and sends no `Origin`.
- **Only this Mac and the home network are served.** The helper closes a connection whose address is not this Mac's own, a private one (10.x, 172.16 to 172.31, 192.168.x, 169.254.x) or a local IPv6 one (`fe80::/10`, `fc00::/7`), before reading anything from it.
- **Four connections at most** may be open that have not said `hello`, and each has five seconds to.

## 3. Pairing

Pairing is started at the Mac and never by a handset.

1. The person at the Mac runs `ratecue-remote-helper pair`. The helper shows a QR code, a six-digit code and a six-digit check number. The QR code and the code are good for 120 seconds and for one handset.
2. **With the camera.** The handset reads the QR code, which holds the helper's address and port, the SHA-256 of its certificate, and a one-time secret of 128 bits as 32 hexadecimal digits:
   `ratecue-remote://pair?host=192.168.1.20&port=47826&cert=<64 digits>&secret=<32 digits>`
   The handset connects, accepts only that certificate, and sends the secret.
3. **Without the camera.** The handset finds the helper by Bonjour, connects, takes whatever certificate it is shown, and sends the six-digit code. It then shows a check number made from that certificate. The person compares it with the one on the Mac and confirms on the handset. This comparison is what identifies the helper, so the handset does not keep the pairing until it is confirmed.
4. The helper answers with a **token** of 256 random bits as 64 hexadecimal digits, made for this handset, and with its own name and the identifier it lists the handset under. The handset keeps the token and the certificate's SHA-256 in the phone's protected storage. The helper keeps the SHA-256 of the token, the handset's name and the time, and not the token.

`pair` is the first message on its connection, in place of `hello`. It carries `secret` or `code`, and the `name` to list the handset under, of 60 characters at most.

```json
{"type": "pair", "id": 1, "secret": "0123456789abcdef0123456789abcdef", "name": "Living room remote"}
{"id": 1, "ok": true, "token": "…", "helper": "Hi-Fi Mac", "handset": "5a1b2c3d"}
```

After the reply the handset closes that connection and opens a new one, which begins with `hello` and the token.

**The check number** is the first eight hexadecimal digits of the certificate's SHA-256, read as a number, modulo 1,000,000, written with six digits. A certificate whose SHA-256 begins `000000ff` gives `000255`.

**Refusals.** A wrong secret or code, a pairing that has run out or been used, and no pairing open at all are answered alike: `unauthorized`, "No pairing is open for this.", and the connection is closed. Five wrong tries end the pairing. A seventeenth handset is refused with `tooManyHandsets`.

**Removing a handset** is done at the Mac, with `ratecue-remote-helper forget`. The helper sends that handset `bye` with the reason `removed` and closes its connections, and its token is refused from then on.

## 4. A session

The first message on a connection is `hello`, with the token from pairing. A connection that has not sent a good one within five seconds is closed.

```json
{"type": "hello", "id": 1, "token": "…", "protocol": 0, "app": "0.1.0 (1)"}
{"id": 1, "ok": true, "helper": "0.1.0", "protocols": [0], "state": { … }}
```

A `hello` with a token the helper does not know is answered `unauthorized`, and one for a version it does not speak `unsupportedProtocol`. Either way the helper then closes the connection. Until a good `hello`, every other request is answered `unauthorized` and the connection closed.

After that the handset may send any request in section 5, and the helper sends events as things change. The state in the reply to `hello` is no more than two seconds old: with no client connected the helper does not look at Music, so it looks afresh for the first one. It waits three seconds at most for that look. A Music that has not answered by then is reported as such: the reply's state has the notice `musicNotAnswering` and no track, and a `state` event follows when Music answers.

The helper sends a WebSocket ping every 15 seconds, and drops a connection that has been silent for 45. After the Mac has slept, the helper does not count the sleep as silence: it keeps the connections it had, pings each at once, and drops only those that do not answer. A handset should still expect its connection to be gone after a sleep, and connect again.

### On the helper's own Mac

Each time it starts, the helper makes a token for its own Mac and writes it, with its port and its certificate's SHA-256, to `~/Library/Application Support/RateCueRemote/helper.json`, which only the account that runs it can read. It removes the file when it stops. `remotectl` and the helper's own commands on that Mac read the file, connect as a handset does, and say `hello` with that token. The token counts only on a connection from the Mac itself: read off the file and used from another device, it is refused.

Four requests are answered for that token alone, because they are what the person at the Mac does: `pairingOpen`, `pairingState`, `handsets` and `forget`. A handset that sends one is answered `unauthorized`. They are not part of what a handset app implements.

Started with `--this-mac-only`, the helper listens on `127.0.0.1` alone, on a port the system chooses, and is not advertised.

## 5. Requests

| `type` | Fields | Reply | Does |
| --- | --- | --- | --- |
| `state` | | `state` | Returns the state as the helper last read it. The position in it is worked out as for an event. |
| `transport` | `action`: `play`, `pause`, `playpause`, `next`, `back`, `previous` or `seek`; `position` with `seek` | | Sends Music the one command. `back` goes to the start of the track, or to the track before when already at the start, as Music's own command does. |
| `search` | `text`, of 200 characters at most; `scope`: `catalog` or `library`; `kind`: `songs` or `albums`; `limit`, at most 50 | `results` | Searches Apple Music's catalog or the listener's library. The library is searched for songs only. |
| `album` | `album`, a reference from a result | `album` with its `tracks` | Lists an album's tracks in order. |
| `playlists` | | `playlists` | Lists the listener's own playlists. Apple Music's playlists in the library are left out of version 0. |
| `play` | `item`, a reference from a result, an album's track or a playlist | | Starts the play sequence. The reply says only that it was accepted. `play` events follow. |
| `artwork` | `ref`, from the state; `size` in pixels | `mime`, `data` in base64 | Returns the current track's picture as a JPEG, no larger than 600 pixels on its longer side. Results carry no picture yet. |
| `musicVolume` | `percent` | | Sets Music's volume. Only `100` is accepted unless the helper's own setting allows the slider. |

A **reference** is an object the helper made and the handset hands back unchanged. The handset does not build one or read into it.

```json
{"source": "catalog", "albumId": 193085545, "trackId": 193085790}
{"source": "library", "libraryId": "…"}
{"source": "playlist", "playlistId": "…"}
```

A **result** carries what the handset shows and the reference to play it:

```json
{"kind": "song", "title": "Take Five", "artist": "The Dave Brubeck Quartet",
 "album": "Time Out", "trackNumber": 3, "discNumber": 1, "duration": 328.832,
 "item": {"source": "catalog", "albumId": 193085545, "trackId": 193085790}}
```

**A request waits its turn with Music,** which the helper asks one thing at a time. Two rules keep a tap from being acted on late.

- A request that changes what Music does, which is `transport`, `musicVolume` and `play`, is sent to Music within five seconds of reaching the helper, or not at all. One that has waited longer is answered `musicTimeout`, and a `play` already accepted gets its `failed` event with that reason.
- While Music is not answering, the helper sends it nothing but its own question about what is playing. That is from the first question Music leaves unanswered until the first it answers, and the state says it with `musicNotAnswering`. Every request of this table that goes to Music is then answered `musicTimeout` at once.

In both cases `message` says that nothing was sent. A Music that has stopped answering acts on what it was sent when it comes back, a minute later at the longest seen, so the handset does not send a tap again by itself.

The handset does not send a `search` for every key pressed. It sends one when the listener submits, or when typing has paused for 400 ms. The helper keeps recent answers and may give one again.

## 6. Events

**`state`** is the whole state, sent whenever anything in it changes and no more than four times a second. The position is not streamed: the handset works it out from `position`, `positionAt` and `player`.

The values below are made up to show the shape.

```json
{
  "type": "state",
  "at": "2026-12-21T16:22:05.120Z",
  "music": {"running": true, "allowed": true, "player": "playing", "volume": 100},
  "track": {
    "title": "…", "artist": "…", "album": "…",
    "duration": 324.0, "position": 1.5, "positionAt": "2026-12-21T16:22:05.100Z",
    "from": "catalog", "artwork": "…"
  },
  "format": {
    "available": true,
    "text": "96 kHz / 24-bit", "rateHz": 96000, "bitDepth": 24,
    "lossy": false, "dolbyAtmos": false,
    "level": "decoderConfirmed", "confirmed": true, "certainty": "Confirmed by Music's decoder"
  },
  "next": {"rateHz": 44100, "bitDepth": 16, "stage": "prebuffered"},
  "device": {"rateHz": 96000, "bitDepth": 24, "switching": true},
  "notices": []
}
```

- `music.allowed` is false when macOS has refused the helper control of Music.
- `track` is absent when Music has no current track.
- `format` comes from RateCue's status and from nowhere else. `level` and `certainty` are RateCue's own `certaintyLevel` and `certainty`. `confirmed` is true for the levels `verified` and `decoderConfirmed`. When RateCue is not running or its status is stale, `available` is false and the other fields are absent.
- `next` and `device` are RateCue's `upcoming`, `deviceRateHz`, `deviceBitDepth` and `switchesDevice`, absent when RateCue gives none. `next` is given only while Music plays, as RateCue's own menu gives it. For a Dolby Atmos item it has `dolbyAtmos` true and no rate.
- The helper sends the state when it changes, and looks at Music once more 0.4 s after each command, because Music goes on reporting its old state for a moment.
- `musicNotResponding` is given once Music has been "paused" with nothing loaded for three seconds. Music passes through that state for a moment as it quits.
- `musicNotAnswering` is given when Music left the helper's last look unanswered, in whole or in part, within its ten seconds. The state then has no track. The first look Music answers takes the notice away.
- `notices` lists what the handset should say in words: `ratecueNotRunning`, `musicVolumeBelowFull`, `musicVolumeZero`, `musicNotResponding`, `musicNotAnswering`, `otherRateSwitcher`, `logHelperNotRunning`.

**`play`** follows a `play` request, once for each stage:

```json
{"type": "play", "request": 7, "stage": "skipping", "track": 2, "of": 3}
```

`stage` is `opening`, `starting`, `skipping`, `playing` or `failed`. `playing` is sent when the track's position has moved, not when Music first says it is playing. `playing` and `failed` end the sequence. `failed` carries a `reason` from section 7, and `playingInstead` with the title and album when something else is left playing.

**`bye`** is sent before the helper closes a connection on purpose, with a `reason`: `stopping`, `removed` when the handset's token was taken away, or `protocol`.

## 7. Errors

A reply with `ok` false has an `error` from this list and a `message` in plain words for the screen.

| `error` | Means |
| --- | --- |
| `unauthorized` | No token, or one the helper does not know. The connection is closed. |
| `unsupportedProtocol` | The helper does not speak the version asked for. `protocols` lists the ones it does. |
| `badRequest` | A field is missing or has a value the helper does not accept. |
| `musicNotRunning` | Music is not open. The helper does not start it unasked. |
| `musicRefused` | macOS has not let the helper control Music. |
| `musicTimeout` | Music did not answer within 10 seconds, and may still act on what it was sent. Or nothing was sent: Music was not answering already, or a command had waited five seconds for its turn. `message` says which. |
| `musicVolumeZero` | Music's own volume is at 0, where Music does not start playing. |
| `musicNotResponding` | Music is "paused" with nothing loaded and does not act on play. `message` says what brought it back in the trials. |
| `tooManyHandsets` | The helper has 16 handsets paired already. One has to be removed at the Mac. |
| `searchUnavailable` | Apple's search service did not answer. |
| `searchLimited` | Too many searches in a short time. `retryAfter` gives seconds. |
| `notStreamable` | The result cannot be played from Apple Music. |
| `wrongTrack` | Music is playing something other than what was chosen. |
| `playFailed` | The play sequence ended without Music playing, or reached the longest time it is allowed: 30 seconds and 2 more for each skip. |
| `replaced` | A newer `play` request took this one's place. |
| `volumeLocked` | A volume other than 100 was asked for while the slider is off. |

## 8. Not in version 0

- Managing the queue: Up Next, play next, play later.
- Browsing the library by artist, album or genre.
- Shuffle and repeat. Music's scripting dictionary has both, and they are simple to add.
- Choosing an AirPlay output.
- Pictures for search results and for an album's tracks. They would come from Apple's image host, which the helper does not contact yet.
- Radio stations, artists' pages and Apple Music's own playlists. In the trials of Dec 21, 2026 a station link left Music not responding.
- Anything that changes RateCue.
