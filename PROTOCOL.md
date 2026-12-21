# RateCue Remote: protocol

**The contract between the helper and a handset**

This is version 0. It may change freely until the first handset build. The [specification](SPECIFICATION.md) says what the product must do, and this page says what passes between the helper and a handset to do it.

**What has been run.** Sections 1 and 4 to 7 were run on Dec 21, 2026, in milestone M2: the helper and `remotectl` spoke every request and event here to each other on one Mac. Sections 2 and 3, finding the helper on a network and pairing, are not built, and neither is TLS. Until they are, the helper listens to its own Mac only: see [On the helper's own Mac](#on-the-helpers-own-mac).

The helper's tests and the app's tests both read the example messages in [`Protocol/fixtures/`](Protocol/fixtures), so that the two sides cannot drift apart unnoticed. The requests there must be read by the helper, and the replies and events there are compared with what the helper writes.

## 1. Shape

- **One connection per handset:** a WebSocket to the helper that names the subprotocol `ratecue-remote.v0`. The helper refuses a connection that does not name it, and one that carries an `Origin`, as a web page in a browser does. On a network the connection is over TLS.
- **Messages are JSON objects** in text frames, UTF-8. Every message has a `type`.
- **A request** from the handset carries an `id`, an integer the handset chooses. The helper answers each request with one **reply** that carries the same `id` and `ok`, true or false.
- **An event** is sent by the helper unasked and carries no `id`.
- **Unknown fields are ignored** by both sides, and so is an unknown event. A field may be added without a new version. Removing a field, or changing what one means, takes a new version and a new subprotocol name.
- **Times** are ISO 8601 in UTC with milliseconds. **Durations and positions** are seconds as numbers.
- **A request is 16 KB at most.** The helper serves eight connections at most.

## 2. Finding the helper

The helper advertises itself on the local network with Bonjour.

| | |
| --- | --- |
| Service type | `_ratecue-remote._tcp` |
| Name | The helper's name, by default the Mac's name |
| `v` | The highest protocol version the helper speaks, `0` |
| `id` | The first 16 hexadecimal digits of the SHA-256 of the helper's certificate |

A paired handset connects only to a helper whose `id` matches the certificate it recorded, and then checks the whole certificate.

## 3. Pairing

Pairing is started at the Mac and never by a handset.

1. The person at the Mac runs the helper's `pair` command. The helper shows a QR code and a six-digit code. Both are good for 120 seconds and for one handset.
2. **With the camera.** The handset reads the QR code, which holds the helper's address and port, the SHA-256 of its certificate, and a one-time secret of 128 bits:
   `ratecue-remote://pair?host=…&port=…&cert=…&secret=…`
   The handset connects, accepts only that certificate, and sends the secret.
3. **Without the camera.** The handset finds the helper by Bonjour, connects, and sends the six-digit code. Both screens then show a six-digit check number made from the helper's certificate. The person compares them and confirms on the handset. This comparison is what identifies the helper, so the handset does not treat the pairing as made until it is confirmed.
4. The helper answers with a **token** of 256 random bits, made for this handset. The handset keeps the token and the certificate in the phone's protected storage. The helper keeps only a hash of the token, with the handset's name and the time.

```json
{"type": "pair", "id": 1, "secret": "…", "name": "Living room remote"}
{"id": 1, "ok": true, "token": "…", "helper": "Hi-Fi Mac"}
```

Five wrong codes or secrets end the pairing. While no pairing is open the helper refuses `pair` without saying more.

## 4. A session

The first message on a connection is `hello`. A connection that has not sent a good one within five seconds is closed.

```json
{"type": "hello", "id": 1, "token": "…", "protocol": 0, "app": "0.1.0 (1)"}
{"id": 1, "ok": true, "helper": "0.1.0", "protocols": [0], "state": { … }}
```

A `hello` with a token the helper does not know is answered `unauthorized`, and one for a version it does not speak `unsupportedProtocol`. Either way the helper then closes the connection. Until a good `hello`, every other request is answered `unauthorized` and the connection closed.

After that the handset may send any request in section 5, and the helper sends events as things change. The helper sends a WebSocket ping every 15 seconds, and drops a connection that has been silent for 45.

### On the helper's own Mac

Until pairing exists, the helper listens on `127.0.0.1` only, on a port the system chooses, and makes a new token each time it starts. It writes the port and the token to `~/Library/Application Support/RateCueRemote/helper.json`, which only the account that runs it can read, and removes the file when it stops. `remotectl` on the same Mac reads that file and says `hello` with the token. A handset never does this.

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
| `musicTimeout` | Music did not answer in time. |
| `musicVolumeZero` | Music's own volume is at 0, where Music does not start playing. |
| `musicNotResponding` | Music is "paused" with nothing loaded and does not act on play. `message` says what brought it back in the trials. |
| `searchUnavailable` | Apple's search service did not answer. |
| `searchLimited` | Too many searches in a short time. `retryAfter` gives seconds. |
| `notStreamable` | The result cannot be played from Apple Music. |
| `wrongTrack` | Music is playing something other than what was chosen. |
| `playFailed` | The play sequence ended without Music playing. |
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
