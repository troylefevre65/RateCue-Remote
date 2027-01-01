# RateCue Remote: protocol

**The contract between the helper and a handset**

This is version 0. It may change freely until the first handset build. The [specification](SPECIFICATION.md) says what the product must do, and this page says what passes between the helper and a handset to do it. A handset here is any paired remote: a tablet, or a device with no camera as an Apple TV is, as much as a phone.

**What has been run.** All of it, on Dec 21, 2026, between the helper and `remotectl` on one Mac: every request and event in milestone M2, and in M3 the encrypted connection, finding the helper by Bonjour, and pairing by the link and by the typed code, over that Mac's own network address. No second device had connected then, and there was no handset app. Since Dec 22, 2026 the owner's phone is paired with the helper on the Hi-Fi Mac and speaks this protocol to it: [the plan](PLAN.md#m5-the-android-app-transport-and-format) has what it has sent and been answered.

The requests `library` and `playlist` were added on Dec 22, 2026, and put that day to the real Music through a helper on the Hi-Fi Mac. They only read. [The plan](PLAN.md#for-m6-from-the-helper-the-librarys-lists) says what came back. Playing a playlist from one of its tracks, added the same day, was run against Music on the Hi-Fi Mac on Dec 23: the track played by itself and Music stopped after it, which [What plays](#what-plays-from-these-lists) now says. The question the helper asks Music before it stops it for a choice from the library, also of that day, was put to the real Music, and a playlist with no tracks was then chosen at the helper on the Hi-Fi Mac with Music playing: it was refused, and Music went on.

The `--json` answers of the helper's own commands were added on Dec 22, 2026. The helper's tests run the built command against a helper with a stand-in for Music: a pairing from its opening to a handset paired, the list, the status and a removal. `status --json` and `handsets --json` were also asked of the helper on the Hi-Fi Mac, before it was updated. A pairing that runs out has not been run through the command.

The request `home` was added on Dec 23, 2026, with `homeLeave` for the helper's own Mac. The helper on the Hi-Fi Mac has it since that evening, with Home turned on there and macOS's question answered. Apple has been asked, and does not know the helper yet, so no Home has come: [Apple Music's Home](#apple-musics-home) says what is taken there without having been seen.

The request `artist`, the kind `artists` of `search`, the library searched for albums and for artists, and `letters` in a list of the library were added on Dec 24, 2026. The helper's tests run them against stand-ins. A build of the helper on the development Mac was also asked each of them, against Apple's search service and that Mac's library, with nothing played. The app has them since the same day, and the owner's phone sent the first two that afternoon: a search of Apple Music for artists, and one artist's albums, each answered by the helper on the Hi-Fi Mac. The library searched for albums and for artists, and a list's letters, had not been sent from a phone by then. [Artists, and a search of the library](#artists-and-a-search-of-the-library) has them.

The request `favorite` and the state's `track.favorite` were added on Dec 24, 2026. The helper's tests run them against a stand-in for Music. A build of the helper on the development Mac read `favorite` for a playing track of the catalog and for one of the library, each as Music itself gave it. At the owner's word the request was then put to Music there, once each way: a favourite track of the library had its mark taken off and set again, and Music and the state agreed each time. [The star](#the-star) has them.

The request `addToPlaylist`, and `takesTracks` on a line of `playlists`, were added on Dec 24, 2026, at the owner's asking. The helper's tests run them against a stand-in for Music. At the owner's word they were run against the real Music on the development Mac that evening, with a scratch playlist that was deleted afterwards: a track of the library was added, and a track of Apple Music that was not in the library was added after the helper had asked it into the library, which the reply says with `addedToLibrary`. [Add to a playlist](#add-to-a-playlist) has them.

The request `updates` was added on Dec 24, 2026, at the owner's asking, with `updatesSwitch` for the helper's own Mac. The helper's tests run them against a stand-in for the place the releases are published, and one reads GitHub's own answer as it came that day. A build of the helper on the development Mac asked GitHub that afternoon and was told of the newest released helper. No handset has asked. [The check for updates](#the-check-for-updates) has them.

The request `upNext` was added on Dec 25, 2026, at the owner's asking, with `musicPairing`, which it takes once for each Mac. The helper's tests run them against stand-ins, and one of them reads an answer that Music gave a trial's program at the Hi-Fi Mac that day. Music has not answered the helper itself yet. [Up Next](#up-next) has them.

The request `openMusic` was added on Dec 26, 2026, at the owner's asking, with `music.canOpen` in the state. The helper's tests run it against stand-ins for macOS and for Music. The helper's own code for opening Music was run that day at the Hi-Fi Mac, by a small program. That evening a helper opened the real Music for `remotectl`, at the development Mac. Helper 0.3.13 is the first released one that does. [Opening Music](#opening-music) has the rest.

The marks `explicit` and `clean`, as `edition` on a song and on an album of the catalog, and `originals` in the reply to a `search`, were added on Dec 26, 2026, when Apple's public search was found to leave out whatever Apple marks explicit. The helper's tests run them against a stand-in for Apple's service that does the same. A build of the helper on the development Mac was also run against the service itself. No handset had asked by then. Helper 0.3.14 is the first released one that has them. [Explicit songs and clean ones](#explicit-songs-and-clean-ones) has them.

The twelve digits of a pairing, as `digits` in what the helper gives its own Mac, were added on Dec 27, 2026, after the owner had noticed that the check number is the same for every remote. Helper 0.3.17 is the first that has them. The helper's tests run them, by a client that sends nothing to a helper the digits do not name. No request of a remote is changed by them. [Pairing](#3-pairing) has them.

The state's field `standstill` was added on Dec 27, 2026, with a `play` and a `next` that go past a track Music does not play. Since the same day the helper can have Music go on by itself, and `over` is true for some seconds after that. Helper 0.3.17 is the first that has all of it. The helper's tests run all of it against a stand-in for Music. What Music makes of a skip there has not been seen. [A track that Music does not play](#a-track-that-music-does-not-play) has them.

The state's field `music.station` was added on Dec 27, 2026, for the question a remote asks [before it puts a song next](#what-a-remote-asks-first). The helper's tests run it against a stand-in for Music. Helper 0.3.18, of the same day, is the first that has it. It has not been seen with a real station.

The request `lyrics` was added on Dec 28, 2026, after the owner had said yes that morning to where the words come from. The helper's tests run it against stand-ins for Music and for the service that has the words. That service was tried by itself that day, at the development Mac. Helper 0.3.19, of the same day, is the first that has the request. It was run once with the real Music that afternoon, at the Hi-Fi Mac, from the command line: 52 lines came from LRCLIB, each with its time, in 0.4 seconds. [The words of a track](#the-words-of-a-track) has them.

The state's field `master` was added on Dec 27, 2026, at the owner's asking: how loud the track was mastered, so that a remote can call it out. The helper's tests run it against a stand-in for RateCue. RateCue 0.11.4 and helper 0.3.18, of the same day, are the first released ones that have the numbers, and none had come from a real RateCue by then. [The state](#6-events) has it.

The helper's tests and the app's tests both read the example messages in [`Protocol/fixtures/`](Protocol/fixtures), so that the two sides cannot drift apart unnoticed. The requests there must be read by the helper, and the replies and events there are compared with what the helper writes.

## 1. Shape

- **One connection per handset:** a WebSocket over TLS to the helper that names the subprotocol `ratecue-remote.v0`. The helper refuses a connection that does not name it, and one that carries an `Origin`, as a web page in a browser does. [Section 2](#2-finding-the-helper-and-the-connection) has the rest.
- **Messages are JSON objects** in text frames, UTF-8. Every message has a `type`.
- **A request** from the handset carries an `id`, an integer the handset chooses. The helper answers each request with one **reply** that carries the same `id` and `ok`, true or false.
- **An event** is sent by the helper unasked and carries no `id`.
- **Unknown fields are ignored** by both sides, and so is an unknown event. A field may be added without a new version. Removing a field, or changing what one means, takes a new version and a new subprotocol name.
- **Times** are ISO 8601 in UTC with milliseconds. **Durations and positions** are seconds as numbers.
- **A request is 16 KB at most.** A reply can be far larger: [a picture](#the-picture) comes in one message of over a megabyte.
- **Twenty connections from the home network at most,** one for each of the 16 handsets that can be paired and four besides, and eight from the helper's own Mac. One more is closed before anything is read from it. The handset is told nothing, and the helper's log says it, once a minute at most. A helper up to 0.3.10 serves eight in all, and its log is silent about it.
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
- **Eight connections at most** may be open that have not said `hello`, from the home network and from the helper's own Mac each, and each has five seconds to. With a helper up to 0.3.10 it is four in all.

## 3. Pairing

Pairing is started at the Mac and never by a handset.

1. The person at the Mac runs `ratecue-remote-helper pair`. The helper shows a QR code, and twelve digits to type. Both are good for 120 seconds and for one handset. For an older app it also shows a six-digit check number.
2. **With the camera.** The handset reads the QR code, which holds the helper's address and port, the SHA-256 of its certificate, and a one-time secret of 128 bits as 32 hexadecimal digits:
   `ratecue-remote://pair?host=192.168.1.20&port=47826&cert=<64 digits>&secret=<32 digits>`
   The handset connects, accepts only that certificate, and sends the secret.
3. **Without the camera.** The person types the twelve digits. The first six are the pairing's **code**. The last six say which certificate the helper has. The handset finds the helper by Bonjour, connects, and works the last six out for the certificate it is shown. Only when they are the same does it accept the certificate, and then it sends the code. Whatever else answers is sent nothing.
4. The helper answers with a **token** of 256 random bits as 64 hexadecimal digits, made for this handset, and with its own name and the identifier it lists the handset under. The handset keeps the token and the certificate's SHA-256 in the phone's protected storage. The helper keeps the SHA-256 of the token, the handset's name and the time, and not the token.

`pair` is the first message on its connection, in place of `hello`. It carries `secret` or `code`, and the `name` to list the handset under, of 60 characters at most.

```json
{"type": "pair", "id": 1, "secret": "0123456789abcdef0123456789abcdef", "name": "Living room remote"}
{"id": 1, "ok": true, "token": "…", "helper": "Hi-Fi Mac", "handset": "5a1b2c3d"}
```

After the reply the handset closes that connection and opens a new one, which begins with `hello` and the token.

**The last six of the twelve digits** are the first eight hexadecimal digits of a SHA-256, read as a number, modulo 1,000,000, written with six digits. It is the SHA-256 of a text in ASCII: the certificate's own SHA-256, in 64 lowercase hexadecimal digits, followed by the code. The certificate `e5697dcbd253c61318bb88a7eb64de02352229c45af2883525657f4c9b13fef6` and the code `123456` give `123456399055`. [`Protocol/rules/typed-code.json`](Protocol/rules/typed-code.json) has more, and the tests of the helper and of the apps read it.

- **Nobody can prepare for them.** The code is new for each pairing and is on the Mac's screen alone, so a certificate that fits cannot be made beforehand. Whoever stands between a handset and the helper has one chance in a million each time somebody types.
- **A mistyped digit** gives a certificate that does not fit, and is found before anything is sent. So it is no wrong try, and the pairing stays open.
- **They are shown in groups of three,** and are taken with spaces or without.

**With an older helper or an older app.** A helper up to 0.3.16 shows the code alone, and an app of before Dec 27, 2026 takes it alone. Either way six digits are typed. The handset then takes whatever certificate it is shown, sends the code, and shows a **check number** made from that certificate: the first eight hexadecimal digits of the certificate's SHA-256, read as a number, modulo 1,000,000, with six digits. A certificate whose SHA-256 begins `000000ff` gives `000255`. The person compares it with the one on the Mac, and the handset does not keep the pairing until it is confirmed. This is weaker: the number is the same for every pairing, so a certificate with the same one can be made beforehand, in seconds, and by the time of the comparison the code is given away. An app goes this way when it is given six digits, and for no other reason: what the Mac's screen shows decides it, and nothing that comes over the network.

**Refusals.** A wrong secret or code, a pairing that has run out or been used, and no pairing open at all are answered alike: `unauthorized`, "No pairing is open for this.", and the connection is closed. Five wrong tries end the pairing. A seventeenth handset is refused with `tooManyHandsets`.

**Removing a handset** is done at the Mac, with `ratecue-remote-helper forget`. The helper sends that handset `bye` with the reason `removed` and closes its connections, and its token is refused from then on.

**A pairing and a removal count once they are written,** with every helper after 0.3.18. The helper writes its list of handsets first, and goes by the new one only when that has worked. Where it has not, the answer is `handsetsUnavailable`, the pairing is over, and the list is as it was, in the file and in the helper: a handset that was to be removed goes on as before. So a helper that is started again knows the same handsets. Up to 0.3.18 such a handset was told that it is paired, and was not any more after the next start.

**A helper that cannot read its list knows of no handset, and says that,** with every helper after 0.3.18. Each `hello` with a handset's token is then refused with `handsetsUnavailable`, "The helper cannot read its list of remotes on the Mac. It lets none in until it can, and tries each time one asks." It is not `unauthorized`, after which an app takes the handset for removed and stops asking. The list is read again at each such `hello`, so the handset is let in as soon as it can be read, with the pairing it has. `pairingOpen`, `handsets` and `forget` are refused with the same code meanwhile, so that no list is written over one that was not read. A list that can be read and is damaged is another case: the pairings in it are lost. It is kept under another name, and every handset has to pair again. Up to 0.3.18 both were taken for that.

## 4. A session

The first message on a connection is `hello`, with the token from pairing. A connection that has not sent a good one within five seconds is closed.

```json
{"type": "hello", "id": 1, "token": "…", "protocol": 0, "app": "0.1.0 (1)"}
{"id": 1, "ok": true, "helper": "0.3.0", "commit": "1a2b3c4", "protocols": [0], "state": { … }}
```

`helper` is the helper's version, and `commit` the commit its build was made from, absent when the build did not say. Since Dec 24, 2026 each released helper has a version of its own, the next after the release before it, so the version tells one release from the next. Every helper released before that day says 0.2.0, and those are told apart by the commit. A `hello` with a token the helper does not know is answered `unauthorized`, and one for a version it does not speak `unsupportedProtocol`. Either way the helper then closes the connection. Until a good `hello`, every other request is answered `unauthorized` and the connection closed.

After that the handset may send any request in section 5, and the helper sends events as things change. The state in the reply to `hello` is no more than two seconds old: with no client connected the helper does not look at Music, so it looks afresh for the first one. It waits three seconds at most for that look. A Music that has not answered by then is reported as such: the reply's state has the notice `musicNotAnswering` and no track, and a `state` event follows when Music answers.

The helper sends a WebSocket ping every 15 seconds, and drops a connection that has been silent for 45. A handset keeps a read waiting at all times: with Apple's own two libraries, one that had none answered no ping, was dropped, and was not told, on Dec 25, 2026. After the Mac has slept, the helper does not count the sleep as silence: it keeps the connections it had, pings each at once, and drops only those that do not answer. A handset should still expect its connection to be gone after a sleep, and connect again.

### On the helper's own Mac

Each time it starts, the helper makes a token for its own Mac and writes it, with its port and its certificate's SHA-256, to `~/Library/Application Support/RateCueRemote/helper.json`, which only the account that runs it can read. It removes the file when it stops. `remotectl` and the helper's own commands on that Mac read the file, connect as a handset does, and say `hello` with that token. The token counts only on a connection from the Mac itself: read off the file and used from another device, it is refused.

Eight requests are answered for that token alone, because they are what the person at the Mac does: `pairingOpen`, `pairingState`, `handsets`, `forget`, `homeLeave`, `homeCheck`, `windowAccess` and `updatesSwitch`. A handset that sends one is answered `unauthorized`. They are not part of what a handset app implements.

`homeLeave` says how [Apple Music's Home](#apple-musics-home) stands at the Mac, and changes it. `on` is whether Home is turned on there: the helper's own switch, off until somebody at the Mac turns it on, and kept from then on. `leave` is macOS's word on whether the helper may use Apple Music: `notAsked`, `allowed`, `refused` or `restricted`. With `allow` true Home is turned on, and where macOS has not answered yet it is set to ask on the Mac's screen. With `allow` false Home is turned off. With no `allow` nothing changes. The reply does not wait for the person at the Mac. It comes at once, with `asking` true while macOS's question is up, and whoever asked looks again. macOS asks once: after an answer, turning Home on brings no question up.

`windowAccess` says whether macOS lets the helper use Music's window, which [Play Next](#play-next) takes: `allowed`, true or false. It asks Music nothing and changes nothing. macOS puts no question for that access, so no request asks for it.

`homeCheck` asks Apple, afresh, whether it knows the helper: whether it gives it what says which developer asks. The reply has `known`, which is true, or it is a refusal in the words `home` gives. With Home off, or without macOS's leave, Apple is not asked. Nothing of the listener's is asked for.

`updatesSwitch` says whether [the check for updates](#the-check-for-updates) is turned on at the Mac, in `on`, and with `on` true or false turns it on or off first. It is on until it is turned off, and what was chosen is kept. Turned off, what the helper had found of the releases is let go.

**A client says when it goes.** `remotectl` and the helper's own commands end a connection with a WebSocket close, and the helper's log then has "A client on this Mac left: it closed the connection." Until Dec 24, 2026 they cut the connection with nothing said, and the log had each command run at the Mac as a connection that was lost.

**For a program on that Mac.** The helper's own commands `status`, `handsets`, `pair`, `forget <id>`, `home`, `stations`, `up-next`, `setup` and `updates` take `--json`, and then print what they have to say as JSON, one object on a line, in place of sentences. It is how RateCue shows the helper in its menu, pairs a handset there and removes one. `hello` is answered with `commit` beside `helper` when the helper's build says which commit it is from, and `status --json` has it too, with `build`, the build's number. Every line carries `interface`, which is 1. It is raised when a field leaves or changes its meaning, and not when one is added, so a reader takes the fields it knows and passes over the rest. No line has the token or the certificate in it.

| Command | Prints | Ends with |
| --- | --- | --- |
| `status --json` | `running`, `version` and `handsets`, the number paired. From an installed helper also `build`, a number that rises with every change to the source, and `commit`, the commit it was built from. With a helper running, also `port` and `processIdentifier`. It answers when no helper runs, from what the helper kept. Where that list is there and cannot be read there is no `handsets`, and `handsetsProblem` says so in words: with every helper after 0.3.18. Up to then the number was 0, and the file was moved aside by the asking. | 0 |
| `handsets --json` | `handsets`: for each one `id`, `name`, `pairedAt` and `connected`. | 0 |
| `pair --json` | First `pairing`, with `digits`, all twelve that a person types, `code`, the first six of them, `check`, the check number of an older app, `seconds` and, when the Mac has an address on a home network, `link`. A helper up to 0.3.16 gives no `digits`. Then how it ended: `paired`, with the handset's `id` and `name`, or `closed`, which is `true`, when none did. With `closed` there is a `problem`, in words, where a handset had the code and could not be paired for another reason: the helper has as many as it takes, or could not write its list. That is with every helper after 0.3.18. | 0 when a handset paired, 2 when none did |
| `forget <id> --json` | `removed`, which is the identifier. | 0 |
| `home --json` | `home`, with `on`, `leave` and `asking`, as `homeLeave` gives them. With `--allow` Home is turned on first, and where macOS then asks, the line is printed when the person at the Mac has answered, or after five minutes with the question still up. With `--off` it is turned off first. With `--check` there is `apple` as well: `known`, from `homeCheck`, and `says`, the helper's words when Apple does not know it. | 0. With `--allow`, 2 unless Home is on and macOS lets the helper use Apple Music. With `--check`, 2 unless Apple knows the helper |
| `stations --json` | `stations`: for each station kept at the Mac for the remotes, in the order they show them, `number`, `title` and `id`, which is Apple Music's name for the station. With `--add <link>` one is kept first, under the name given with `--name`. With `--remove <number>` one is taken off the list first. It needs no running helper. The `id` of a listener's own station stands for that listener. | 0 |
| `up-next --json` | `upNext`, with `available`, true when Music tells the helper what it plays next. It then has `tracks`, how many Music named, and otherwise `says`, the helper's words for why not. With `--pair`, when Music does not know the helper yet, first `musicPairing`, with `passcode`, `name` and `seconds`, and then the line with `upNext`, once somebody typed the passcode in Music or nobody did in time. | 0 when it is available, 2 when it is not |
| `setup --json` | `setup`, with `music`, which is `allowed`, `refused`, `notRunning` or `notAnswering`; `window`, true when the helper may use Music's window; `upNext`, true when Music tells the helper what it plays next, and absent when that was left alone with `--no-up-next` or Music was not reached; `home`, where Home is turned on and was not left alone with `--no-home`, with `on`, `leave`, and, once Apple was asked for Home, `apple`, true when it gave it, and `says`, the helper's words when it gave none; `handsets`, with `paired` and `connected`, or `handsetsProblem` as with `status`, in the helper's words; `canPair`, true when a remote can be paired, whatever else is left; and `ready`, true when nothing is left. Both are false beside `handsetsProblem`, since no pairing can be opened then. A refusal by Apple is something left where Apple knows the helper. That it does not know it is nothing left, since nobody at the Mac can mend that. Up to helper 0.3.19 it was, and the setup turned Home on. It is printed when the command has brought up what macOS is asked for and waited for the answers. Where Music does not know the helper yet, a line with `musicPairing` comes before it, as from `up-next --pair`. | 0 when nothing is left, 2 when something is |
| `updates --json` | `updates`, with `on`, whether the check is turned on at the Mac. When it is on, also `helper`, `app` and `lookedAt`, as the reply to `updates` gives them, or `says`, the helper's words when the releases could not be looked at. With `--now` the helper looks now. With `--off` and `--on` the check is turned off or on first. | 0, and 2 when the check is on and the releases could not be looked at |
| Any of them, when it fails | `error`, in the words a person would have been given. A word too many, a number that is none and an option that the command does not have are such a failure, and nothing is done then: with every helper after 0.3.19. Up to then they were passed over, and the command ran. | 1 |

A program that stops `pair --json` before it ends closes nothing: the helper keeps the pairing open for the rest of its two minutes, as it does when the command is stopped at a keyboard. A helper built before Dec 22, 2026 does not know `--json`. It answers in sentences and acts on the rest of the command, so a program asks `status --json` first and asks nothing more of a helper that does not answer it with `interface`.

Started with `--this-mac-only`, the helper listens on `127.0.0.1` alone, on a port the system chooses, and is not advertised.

## 5. Requests

| `type` | Fields | Reply | Does |
| --- | --- | --- | --- |
| `state` | | `state` | Returns the state as the helper last read it. The position in it is worked out as for an event. |
| `transport` | `action`: `play`, `pause`, `playpause`, `next`, `back`, `previous` or `seek`; `position` with `seek` | | Sends Music the one command. `back` goes to the start of the track, or to the track before when already at the start, as Music's own command does. A `seek` to the end of the track, or past it, begins the next one. After the last track of an album Music stops then, with no track on. A `seek` names no track and is for the one that the state last named: where Music has gone on to another by itself since, nothing is moved, and the answer is `wrongTrack`. Where Music stands at [a track that it does not play](#a-track-that-music-does-not-play), `play`, `playpause` and `next` go past it. |
| `search` | `text`, of 200 characters at most; `scope`: `catalog` or `library`; `kind`: `songs`, `albums` or `artists`; `limit`, at most 50 | `results`, and `originals` or `retryAfter` | Searches Apple Music's catalog or the listener's library, for songs, for albums or for artists. [Artists, and a search of the library](#artists-and-a-search-of-the-library) has the rest, and [Explicit songs and clean ones](#explicit-songs-and-clean-ones) has the two fields beside the results. |
| `album` | `album`, a reference from a result | `album` with its `tracks` | Lists an album's tracks in order. |
| `artist` | `artist`, a reference from a result of a search of the catalog for artists | `artist` with its `albums` | Lists the albums of an artist of Apple Music. |
| `playlists` | | `playlists` | Lists the listener's own playlists. Apple Music's playlists in the library are left out of version 0. A playlist that a track can be added to has `takesTracks` true. |
| `playlist` | `playlist`, a reference from `playlists`; `offset`; `limit`, at most 200; `fresh` | `playlist` with its `tracks` | Lists a playlist's tracks in the playlist's own order. [The library](#the-library) has the rest. |
| `library` | `list`: `artists`, `albums`, `songs`, `genres` or `composers`; `within`, a reference from an earlier `library` reply; `offset`; `limit`, at most 200; `fresh` | `library` with its `items` | Lists the listener's library, or the part of it that `within` names. [The library](#the-library) has the rest. |
| `play` | `item`, a reference from a result, an album's track, a playlist, a playlist's track or a line of Home | | Starts the play sequence, in the order of what was chosen. The reply says only that it was accepted. `play` events follow. [A station](#a-station) has what is different for one. |
| `playShuffled` | `item`, a playlist's reference | | Plays the playlist in an order of Music's making. Answered as `play` is, with `play` events after it. [Shuffle](#shuffle) has the rest. |
| `artwork` | `ref`, from the state or from a result; `size` in pixels, from 32 to 1200, and 600 where there is none | `mime`, `data` in base64 | Returns a picture as a JPEG, no larger than `size` pixels on its longer side: the current track's, by the `ref` the state gives, or the cover of an album, by the `artwork` that a result or a line of [Up Next](#up-next) gives. For a picture that is Music's, of a track that has just begun, the answer waits until the track has played for five seconds, and for some tracks there is none before 15. [The picture](#the-picture) has the rest. |
| `lyrics` | `ref`, the `artwork` the state gives for the track that plays; `ask`, a list of the services that may be asked, `lrclib` being the one there is | `lyrics` with its `lines` | Gives the words of the track that plays, line by line. It changes nothing, and Music is not asked. [The words of a track](#the-words-of-a-track) has the rest. |
| `musicVolume` | `percent` | | Sets Music's volume. Only `100` is accepted unless the helper's own setting allows the slider. |
| `shuffle` | `on`, true or false | | Turns Music's shuffle on or off. What is playing goes on. [Shuffle](#shuffle) has the rest. |
| `repeat` | `mode`: `off`, `one` or `all` | | Sets Music's repeat. What is playing goes on. [Shuffle](#shuffle) has the rest. |
| `favorite` | `ref`, the `artwork` the state gives for the track that plays; `on`, true or false | | Marks the track that plays as a favourite of the listener's, or takes the mark off. It changes the listener's library. What plays goes on. [The star](#the-star) has the rest. |
| `addToPlaylist` | `ref`, the `artwork` the state gives for the track that plays; `playlist`, a reference from `playlists` | | Adds the track that plays to one of the listener's playlists. It changes the listener's library. What plays goes on. [Add to a playlist](#add-to-a-playlist) has the rest. |
| `playNext` | `item`, a reference to one track: a song from a result, an album's track, a track of the library or a playlist's track | | Puts the track after the one that plays. What is playing goes on, and no event follows. [Play Next](#play-next) has the rest. |
| `upNext` | | `upNext` with its `tracks` | Lists what Music has lined up after the track that plays. It changes nothing. [Up Next](#up-next) has the rest. |
| `musicPairing` | `open`, true to begin it and false to end it | `musicPairing` with `open` and `added`, and while it is open `passcode`, `name` and `seconds` | Makes the helper one of Music's remotes, which `upNext` takes once for each Mac. [Up Next](#up-next) has the rest. |
| `openMusic` | | | Opens Music on the helper's Mac when it is not open. It plays nothing. [Opening Music](#opening-music) has the rest. |
| `updates` | `fresh`, true to look now | `updates` with `helper`, `app` and `lookedAt` | Says whether a newer helper is released, and which app is the newest. It installs nothing. [The check for updates](#the-check-for-updates) has the rest. |
| `home` | | `home` with its `sections` | Gives the stations kept at the helper's Mac, and Apple Music's Home for the account Music is signed in to there: what Apple Music has picked for that listener. Apple is asked for its part, and Music is not. [Apple Music's Home](#apple-musics-home) has the rest. |

A **reference** is an object the helper made and the handset hands back unchanged. The handset does not build one or read into it.

```json
{"source": "catalog", "albumId": 193085545, "trackId": 193085790}
{"source": "library", "libraryId": "…"}
{"source": "playlist", "playlistId": "…"}
{"source": "playlistTrack", "playlistId": "…", "libraryId": "…", "index": 2}
{"source": "librarySet", "artist": "Miles Davis", "album": "Kind of Blue"}
{"source": "catalogArtist", "artistId": 20425617}
{"source": "station", "stationId": "ra.978194965"}
```

A **result** carries what the handset shows and the reference to play it. A song or an album of the catalog also has `artwork`, the name of its cover, where the search service gave one: [The picture](#the-picture) has what it is asked for by. And it has `edition` where Apple marks it as [explicit or clean](#explicit-songs-and-clean-ones).

```json
{"kind": "song", "title": "Take Five", "artist": "The Dave Brubeck Quartet",
 "album": "Time Out", "trackNumber": 3, "discNumber": 1, "duration": 328.832,
 "item": {"source": "catalog", "albumId": 193085545, "trackId": 193085790}}
```

### The library

`library` lists the listener's library from an index the helper holds. Music is asked for the whole library at once, and every list is then made from memory: the next page, the albums of an artist and the songs of an album come without Music being asked again.

```json
{"type": "library", "id": 23, "list": "albums", "within": {"source": "librarySet", "artist": "Miles Davis"}, "offset": 0, "limit": 100}
{"id": 23, "ok": true, "library": {"list": "albums", "total": 1, "offset": 0, "revision": "de94706d886f", "items": [
  {"kind": "album", "title": "Kind of Blue", "artist": "Miles Davis", "trackCount": 2, "year": 1959,
   "item": {"source": "librarySet", "artist": "Miles Davis", "album": "Kind of Blue"}}]}}
```

- **Five lists.** `artists`, `albums`, `genres` and `composers` give items of the `kind` `artist`, `album`, `genre` and `composer`, each with a `trackCount`. An album has its `artist` and, when a track has one, a `year`. The others have an `albumCount`. `songs` gives results as a search of the library does, with `trackNumber` and `discNumber` where Music has them.
- **Narrowing.** The `item` of an artist, an album, a genre or a composer is a reference of the source `librarySet`. Sent back as `within`, it limits any of the five lists to that part of the library. The references in the answer carry the narrowing on: the albums listed within a genre list, when opened, only their songs of that genre. Without `within` a list is of the whole library.
- **The artist an album is listed under** is a track's album artist when it has one, "Various Artists" for a track of a compilation that has none, and otherwise the track's artist. So a compilation is one album. Names that differ only in capitals are one name.
- **Order.** Lists are in the order of Music's own sort words where a track has them, and otherwise of the name without a leading "The", "A" or "An". Capitals and accents make no difference, and a number counts as a number. The songs of an album are in the album's order, by disc and then by track number. Other songs are by title.
- **An empty `title`** is an artist or an album Music has no name for. Such tracks are listed under one artist and one album with an empty title, last, and the handset says in its own words what that is. A track with no genre is in no genre, and one with no composer under no composer.
- **Pages.** `offset` is how many items to pass over, 0 unless given, and `limit` how many to send, 100 unless given and 200 at most. `total` is how many the whole list has. An `offset` past the end gives no items and the `offset` of the end.
- **`revision`** is the same for the same library and changes when a track is added, removed or named anew, or comes to be passed over or to be played again. A handset that pages through a list and sees another `revision` starts the list again.
- **A track Music passes over has `passedOver`:** `unticked` for a track whose tick is off in the library, and `noFile` for a track Music holds as a file and has no file for. Music does not play either when it plays the list the track is in. A track Music plays has no such field. It is on a song of a `library` list, a track of a `playlist` and a result of a search of the library. A handset shows such a track as one that a list goes past, and passes over a value it does not know. A helper built before Dec 24, 2026 gives the field for no track. [What plays](#what-plays-from-these-lists) has what a choice of such a track does.
- **`letters` says where each letter begins,** in the whole list and not in the page: for each letter that has a line, `letter` and `offset`, which is how many lines come before the first under it. A handset that shows letters down the edge of a list asks for the page at that `offset`. The letter is the first of the words the list is in order by, as A to Z with case and accents set aside, so an artist Music sorts without its "The" stands under the letter after it. Every line that begins with anything else, a digit or a sign or no name, stands under `#`, which is given once, at the first such line. It comes with a list's first page, the one from `offset` 0, and with no later page. The songs of one album have none: they are in the album's order. A helper built before Dec 24, 2026 gives none.
- **How old a list may be.** What was read of Music answers for 60 seconds. After that the next request has Music asked again, which took about half a second on the Hi-Fi Mac, for 28 tracks. With `fresh` true the helper asks Music again unless it did within the last 5 seconds: for the listener who pulls a list down to see what was just added.
- **While Music cannot be asked,** which is while it is not answering and while a play sequence is under way, a list is answered from what was last read, however old. When nothing was read yet the reply is `musicTimeout` in the first case, and waits for the sequence in the second.

`playlist` lists one of the listener's playlists in the playlist's own order, with the same `offset`, `limit` and `fresh`. What was read of a playlist answers for 60 seconds as well, for the eight playlists last asked for.

```json
{"type": "playlist", "id": 26, "playlist": {"source": "playlist", "playlistId": "00000000000000AB"}, "offset": 0, "limit": 100}
{"id": 26, "ok": true, "playlist": {"title": "Evening", "total": 2, "offset": 0,
  "item": {"source": "playlist", "playlistId": "00000000000000AB"}, "tracks": [
  {"kind": "song", "title": "So What", "artist": "Miles Davis", "album": "Kind of Blue", "duration": 562,
   "item": {"source": "playlistTrack", "playlistId": "00000000000000AB", "libraryId": "00000000000000A1", "index": 1}}]}}
```

A playlist Music does not have is answered `badRequest`. A playlist may hold tracks that are not in the library, and may hold one track twice. A track of it that Music passes over has `passedOver`, as in a list of the library: on the Hi-Fi Mac on Dec 23, 2026 a playlist played from its top went from its first place to its third, seventh and eighth, and the four between were two tracks not ticked and two that Music had no file for.

A helper built before these two requests answers each `badRequest`, "The helper does not know the request …", and that is how a handset tells that the helper it has found is older. The helper's version did not change with them.

#### What plays, from these lists

- **A song of a `library` list** plays as a result of a library search does: that track, directly. Music then has that one track lined up and nothing after it, going by its own log on the Hi-Fi Mac on Dec 23, 2026. What is heard when such a track ends was not listened for.
- **A playlist's first track** plays the playlist on from there: the helper has Music play the playlist whole, which begins with that track, and checks the track Music begins. When Music begins another, as when the first place holds a track it passes over, the helper stops that one at once and plays the chosen track by itself.
- **A track further down a playlist** plays the playlist on from there as well, since Dec 26, 2026. The helper has Music play the playlist whole and then go straight to the chosen track, by [Music's own Remote service](#up-next), and checks the track Music comes to. The tracks a list goes past are not counted. [The plan](PLAN.md#straight-to-a-chosen-track) has the trial.
- **Such a track plays by itself, and Music stops after it,** where Music [does not know the helper](#up-next) as one of its remotes, where Music did not go to the track, for a track that a list goes past, for a further place of the track the playlist begins with, and for any track of a playlist that is chosen to be shuffled. Then it is played by Music's command for a track of a playlist, and on the Hi-Fi Mac on Dec 23, 2026 Music took that command as the one track: the owner's playlist of 129 tracks, chosen at its first place, played that track and stopped, and a `next` sent after such a choice had nothing to go to. Up to helper 0.3.11 every track further down plays so.
- **The whole playlist,** chosen as a playlist, plays on to its end.
- **The reference of a playlist's track** says the track and its place in the playlist, counted from 1. When the track is no longer at that place the helper plays the first place the track is at, and when it has left the playlist the sequence fails with `playFailed`, "Music no longer has what was chosen."
- **A track Music has no file for is not sent to Music.** `play` for a track with `passedOver` of `noFile` fails with `playFailed`, "Music has no file for that track, and does not play it. Nothing was sent to Music." The `failed` event is the only one, and what was playing goes on. The helper asks Music about the track afresh, so a track that has lost its file since it was listed is refused too. What Music does when told to play such a track was not tried.
- **A track that is not ticked is sent to Music like any other.** Music passes it over in a list. Whether it plays one that is chosen by itself was not tried.
- **An artist, an album, a genre or a composer is not played.** `play` with a `librarySet` reference is answered `badRequest`. Music's scripting plays a track or a playlist and has no command for anything between, and a playlist made for the purpose would change the library, which the product never does.

**Music is asked before it is stopped.** The sequence for a choice from the library, which is a `library`, `playlist` or `playlistTrack` reference, begins with a stop. Before the stop the helper asks Music how many tracks there are to play. A playlist with no tracks fails with `playFailed`, "That playlist has no tracks to play." A track or a playlist that Music no longer has fails with `playFailed`, "Music no longer has what was chosen." In both the `failed` event is the only one, Music was sent no command, and what was playing goes on. Until Dec 22, 2026 the stop went out first, and what was playing ended with nothing to follow it.

### Artists, and a search of the library

```json
{"type": "search", "id": 35, "text": "brubeck", "kind": "artists"}
{"id": 35, "ok": true, "results": [
  {"kind": "artist", "title": "The Dave Brubeck Quartet", "artist": "", "genre": "Jazz",
   "item": {"source": "catalogArtist", "artistId": 20425617}}]}
{"type": "artist", "id": 36, "artist": {"source": "catalogArtist", "artistId": 20425617}}
{"id": 36, "ok": true, "artist": {"title": "The Dave Brubeck Quartet",
  "item": {"source": "catalogArtist", "artistId": 20425617}, "albums": [
  {"kind": "album", "title": "Time Out", "artist": "The Dave Brubeck Quartet", "trackCount": 7,
   "item": {"source": "catalog", "albumId": 193085545}}]}}
```

- **A search of the catalog for `artists`** gives results of the `kind` `artist`, each with its name as `title`, its main `genre` where the search service gives one, in the service's words, and a reference of the source `catalogArtist`. It counts among the twenty searches a minute, and an answer is kept and given again, as for songs and albums.
- **`artist` lists that artist's albums,** 200 at most, in the order Apple's search service gives them, each as a search for albums gives an album: with the reference that `album` opens and `play` plays. So an artist adds nothing to what is played. `title` is the artist's name. An artist the service does not have is answered `badRequest`, "Apple Music has no such artist."
- **An artist is listed and not played.** `play` and `playNext` with a `catalogArtist` reference are answered `badRequest`. Music plays nothing for a link to an artist's page, as the trials of Dec 21, 2026 found.
- **A search of the library** is answered from the index the lists are made from. Music is asked only when what was read of it is older than a list may be. Each word of `text` has to be there, as a word of a name or as a part of one, and in any order. Case and accents are set aside. What a name has besides letters and figures may be typed or left out: "don't" and "dont" both find "Don't", and so does "don’t", with the round apostrophe that an iPhone writes by itself.
- **For `albums` or `artists`** the words are looked for in the album's title or the artist's name. What is found is what the list of that kind gives: an album with its `artist`, `trackCount` and `year`, an artist with its `trackCount` and `albumCount`, each with its `librarySet` reference, in the list's order. So a result opens as a line of the list does.
- **For `songs`** they are looked for in the title, the artist, the album, the album's artist, the composer and the genre, and the next word may be in another of them. The songs with every word in the title come first, and then the others, each in the list's order. The line of a song is as it was.
- **A helper up to 0.3.10 has Music search for songs.** Music finds the same, but nothing by a round apostrophe, and it looks in a track's comment and in its kind of file as well. It is then asked for each value of each song found: 4.9 seconds for 40 songs at the Hi-Fi Mac, while whatever else a handset asks of Music waits. Such a helper looks for the text for `albums` or `artists` as one piece, and not word by word.
- **A helper built before Dec 24, 2026 answers `badRequest`** to each: "The library is searched for songs." for albums of the library, "search needs a scope of catalog or library and a kind of songs or albums." for artists, and "The helper does not know the request …" for `artist`. Nothing is sent to Apple or to Music for a request it refuses.
- **The app sends them since Dec 24, 2026.** A search of Apple Music for artists and one artist's albums were asked from the owner's phone that day. The two searches of the library had not been by then.

### Explicit songs and clean ones

```json
{"type": "search", "id": 50, "text": "say it plain", "kind": "songs"}
{"id": 50, "ok": true, "originals": true, "results": [
  {"kind": "song", "title": "Say It Plain", "artist": "The Tin Lanterns", "album": "Plain Spoken", "edition": "explicit",
   "trackNumber": 4, "discNumber": 1, "duration": 214.5, "item": {"source": "catalog", "albumId": 1001, "trackId": 100101}},
  {"kind": "song", "title": "Say It Plain", "artist": "The Tin Lanterns", "album": "Plain Spoken", "edition": "clean",
   "trackNumber": 4, "discNumber": 1, "duration": 214.5, "item": {"source": "catalog", "albumId": 1002, "trackId": 100102}}]}
```

- **`edition` says which of two editions a song or an album of the catalog is,** where Apple marks it as one of them: `explicit` for the original, with every word in it, and `clean` for the one that some words were taken out of. The two have one title, one artist and mostly one album's name, so nothing else tells them apart in a list. Most songs have neither mark, and then there is no such field. A song without such words has none on an explicit album either. The results of a search have it, the albums that `artist` lists, the reply to `album` for the album itself, and each of its tracks. What comes from the listener's library has none, because Music's scripting does not say. A word a handset does not know is to be taken for none.
- **Apple's public search leaves out what Apple marks explicit,** songs and albums, whatever way it is asked. [The plan](PLAN.md#the-originals-a-search-leaves-out) has how that was found. It gives the clean edition where there is one, and otherwise songs of the same name by others. Its lists of an artist's songs and of an artist's albums have the originals. So `artist` and `album` have always had them, and a `search` had none up to helper 0.3.13.
- **The helper looks for them in these lists,** in one more question to the same service for a search of songs or of albums. It asks for the artists whose name is in the text, for those of the clean editions that were found, and where nobody is named, for those of the first results: three artists at most, with 100 songs of each of one or two, and 50 of each of three. Many a band is called like somebody's song. So where the text is the title of a song that was found, a name in it counts as an artist's only if the first result is by that artist. A list is kept for an hour, so whoever types on for the same artist waits for no other.
- **The answer may have nothing by the artist who is meant,** where every song with these words is explicit. Then it is an artist who was named in a search before, or the helper asks the service for artists by the whole text, and takes one whose whole name is in it. Where the text is the title of a song that was found, that is not asked. Covers then often say whose the original is, as "(Made Famous by …)" or "(… Cover)", and the artist whom most of them name counts as one who was named.
- **An original takes the place of its clean edition,** and the clean edition goes to the end: a fifth of `limit` is kept for those that were found first. An original with no clean edition in the answer is put in where each word that was typed begins a word of its title, its artist's name or its album's, beside its artist's other songs. Where the text names the artist, all of that artist's originals with these words come first, in the order of Apple's list, which has the best known first.
- **A song far down in its artist's list takes one question more, or two.** Where the text names the artist and nothing that was found has every word, 200 songs are asked for, which is the most the service gives. Where a clean edition among the first ten has no original in the lists, its artist's albums are asked for, and then the songs of the album that is the original of its own.
- **`originals` is true when all this was done,** whether or not it brought any. It is missing from an older helper, and in four cases from this one: a list did not come in time, too many searches were made a moment before, somebody tapped something meanwhile, or the same handset has sent another search since. The answer has what was found by then. Where such an answer is empty, a handset may say that explicit songs are left out of it, and that the artist's albums have them.
- **`retryAfter` is there in the first three of these cases,** beside the results: the seconds after which the same search may have the rest. A handset sends it once more then, by itself, while the words are still in its field. The search itself is kept for five minutes, so only what was missing is asked for. It is 3 where a list was late or somebody tapped, and after too many searches it is the time until two questions may go out again.
- **No search waits long for them.** All that is asked for them has six seconds together, and none after the tenth second from the request, since a handset gives an answer 13. A newer search of the same handset waits for nothing that is still being asked for an older one: that is given up at once.
- **Nor does anybody who taps.** An album or an artist to open, and a track of the catalog to play or to put next, take their turn at once, on whichever handset the search was made. What is still being asked for it is given up.
- **These questions count among the twenty searches a minute,** and as those for a cover they stop at twelve in the last minute, so that eight are left to whoever types.
- **It takes longer once.** At the development Mac 31 searches took 0.5 to 3.7 seconds, half of them less than 1.8, and one before them took 5.3. With the list kept a search took 0.3 to 0.9, as it did before.
- **What it still does not find:** an explicit song with no clean edition where the text names nobody, no cover does, and none of the first results is by its artist, and one that is beyond the 200th in its artist's list. The artist's albums have both.
- **Apple is told nothing more** than the text once more, a name out of its own answer, and which artists and albums the lists are wanted of, by the numbers it gave for them.

### The picture

`artwork` gives the picture of the track that plays, under the `ref` the state names it by. For a track of the library or of a playlist it is the picture Music holds. For one of those that streams from the account's cloud library it is the album's cover from Apple, where there is one. For a track of Apple Music's catalog it is the album's cover from Apple, and where that is not to be had, the picture Music gives its remotes.

- **A track of the catalog has its cover from Apple's image host,** and Music is not asked for it. Apple's search service gives the address of each album's cover, and the helper keeps it for every album it looks up: to list it, to play it, or to put a track of it next. When the playing track is one of those, by its title and its album's, the cover is fetched from that address, kept, and given at once: there is no wait for the track to be five seconds in. The host is sent no account and no identifier. It sees which cover is asked for.
- **Why Music is not asked for such a track.** For a track that was put next, Music gives the cover of the track that was playing when it was put next, and goes on giving that cover whenever the track plays. Seen on Dec 24, 2026 at the Hi-Fi Mac, on the owner's phone, and made to happen again at the development Mac with three tracks: the one chosen had its own cover, and each of the two put next had the cover of the track before it. One of them, chosen by itself afterwards, still had the wrong one. Music marks nothing about such a picture: `downloaded`, `format` and `kind` of the artwork were the same for a right cover and a wrong one. On the evening of Dec 25, 2026 it was so for a track of a station as well, which nobody had put next: Music's scripting gave the cover of the track before, and still did nearly three minutes into the track.
- **When Apple's image host gives no cover,** the answer is `badRequest`, "There is no picture for that.", and Music's picture is not given in its place, since it may be another track's. The helper's log says why, with no address and no title. The cover is asked for again at the next request.
- **A track of the catalog that the helper never looked up is asked for by its words,** since Dec 24, 2026, at the owner's word: one put next before the helper was started again, or one started at the Mac itself. The helper asks Apple's search service for the track's title, artist and album as one search, and takes the song with the same title on an album of the same name, with case, accents and spacing set aside. Of several it takes one by the same artist first, and then the nearest in length. That album's cover is fetched as above, and given at once. The service is sent those words and the store's country, with no account and no identifier: it sees which track of the catalog plays. A track of the library is never asked for there.
- **Where none of those songs is the track, its album is asked for,** since Dec 25, 2026, in a second search: by the artist and the album, without the title. The cover wanted is the album's, and the service may have the title in other words. The helper takes an album of the same name by the same artist, or where there is none, one by an artist whom the track names among others. An album of the same name by anybody else is another album, with another cover, and is not taken. The service is sent nothing that was not in the first search. For a track with no artist there is no second one.
- **Where that search has no such album either, it is looked for among its artist's albums,** since the evening of that day. The service leaves out of its searches some albums that it has, and has them in its list of the artist's: whatever Apple marks explicit is [among these](#explicit-songs-and-clean-ones), as was found a day later. The helper asks for the artist by name, and then for the albums of the artist of that name, 200 at most, and takes one as above. The service is sent the artist's name, and then the number it gave for the artist.
- **Each search is made once for a track.** What was found is kept, and so is a track for which nothing was found. Each counts among the twenty searches a minute. A cover's searches stop at twelve in the last minute, whoever made them, so that eight are left to whoever types. The cover is then had as where the service does not answer, below. The helper's log has a line for a cover found so, by the track's number and with none of its words: "The cover of track-… was found by its words, at Apple's search service." For one the second search found it has "by its album's words", and for one from the artist's list "among its artist's albums".
- **When the service has it in none of these ways, or does not answer,** the picture is the one Music's own Remote service has of the track that plays, which is the service the helper has [what comes next](#up-next) from. It gave the right cover where Music's scripting gave the one of the track before. Its answer does not say whose picture it is. So the helper asks it what plays, before the picture and after it, and gives the picture when it was this track both times. It is asked no sooner into a track than the scripting is, and nothing of what it gave is kept.
- **Where that service has none either,** or Music does not know the helper as one of its remotes, the answer is `badRequest`, "There is no picture for that." Music's scripting is asked for the picture of a track of the catalog in no case: none is better than another track's, which a handset keeps for as long as the track plays. The helper's log says why, by the track's number and with none of its words. A search service that did not answer is asked again at the next request.
- **A helper up to 0.3.10 has no list of the artist's albums,** and gives the picture of Music's scripting where neither search has the track.
- **What led to it.** On Dec 24, 2026 the owner put a track next from the phone at 3:05 PM. The helper on the Hi-Fi Mac was replaced by a new release at 3:07 PM, and the track played at 3:09 PM with the cover of the album that had played before it: the new helper had looked nothing up, asked Music, and Music gave that cover. It was made to happen again at the development Mac that afternoon, with a helper of this kind started after a track was put next. That helper gave the track's own cover in 2.1 s, two seconds into the track, where Music itself gave the other album's.
- **A helper built before Dec 24, 2026 has every picture from Music.**

**A picture is 1200 pixels across at most, since the afternoon of Dec 25, 2026,** and 600 from a helper built before.

- **A larger `size` is no error.** It is taken as the most the helper gives. So a handset asks any helper for the size it draws, and draws what comes. The picture says its own size.
- **No picture is made larger than it is.** Some covers are smaller at Apple than what is asked for, and come so.
- **What one weighs,** from the covers of thirteen well-known albums that day: 24 to 246 KB at 600 pixels with 110 in the middle, and 67 to 735 KB at 1200 with 344 in the middle. In base64 it is a third more, in one message. Of a hundred covers asked for at 1200 pixels at the Hi-Fi Mac that evening, the messages had 82 KB to 1.15 MB, with 489 KB in the middle. Three were over the 1 MiB at which Apple's `URLSession` ends a connection unless it is told to take more. Its Network.framework took them all.

**The lines of a list have their covers by a name,** since Dec 24, 2026, for what is of Apple Music's catalog. The lines of [Up Next](#up-next) have theirs so as well, [each of them](#the-covers-of-up-next) since helper 0.3.14.

```json
{"kind": "album", "title": "Time Out", "artist": "The Dave Brubeck Quartet", "trackCount": 7,
 "artwork": "cover-193085545", "item": {"source": "catalog", "albumId": 193085545}}
{"type": "artwork", "id": 40, "ref": "cover-193085545", "size": 200}
{"id": 40, "ok": true, "mime": "image/jpeg", "data": "…"}
```

- **`artwork` on a result is the name of its cover.** A song and an album found in the catalog have it, and so have the albums `artist` lists and the tracks `album` lists. The reply to `album` has it for the album itself. It is one name for an album and for each of its tracks, so that an album's screen asks for one picture. An artist has none: the search service gives no picture for one. A line of the library, a playlist and a line of Home have none either.
- **A handset hands the name back as the `ref` of `artwork`,** unchanged, with the `size` it wants. 200 pixels does for a line on any phone. The cover comes from Apple's image host, as the playing track's does, with nothing playing and Music asked nothing.
- **The helper keeps the covers it fetched,** 160 of them and 16 MB together at most, and fetches four at a time at most. One it has in a larger size does for a smaller one. A handset asks for the pictures of the lines on show, and not for a whole list at once: a connection that sends more than forty requests in two seconds is closed, pictures among them.
- **A name stays good.** After the helper was started again it has no address for a name it gave before. It then looks the album up, which counts among the twenty searches a minute, and fetches the cover.
- **A cover whose address the helper knows waits behind no search,** in that helper, and neither does the playing track's.
- **When there is no cover to give,** the answer is `badRequest`, "There is no picture for that.": an album the catalog does not have, a host that gave none, or a helper with no way to that host. The handset shows the line without a picture.
- **When the album has to be looked up and a minute's searches are used up,** the answer is `searchLimited` with `retryAfter`, in that helper. Covers stop at twelve searches in the last minute, whoever made them, so that eight are left to whoever types. The handset asks for that cover again after so many seconds. The helpers released before it take all twenty for such a cover, and then answer `badRequest`.
- **A helper built before Dec 24, 2026 gives no `artwork` on a result,** and answers `badRequest` to a name of this kind.

- **A track that streams from the account's cloud library has its album's cover from Apple,** since helper 0.3.16, by the number that the album has in Apple's store. That is a track of the library which Music's scripting calls a `shared track`. Music's Remote service gives the number, as [for the covers of Up Next](#the-covers-of-up-next), and the number is all that Apple is sent: no word of a track of the library goes there. The cover comes at once, and for a track that stands paused as well. Music is then not asked for a picture of the track, and it is over such tracks that it has stopped answering.
- **Where Music gave no number for the album, or Apple gives no cover for it,** Music is asked for the picture as before, by the rules below. While a request waits for its time, the number is looked for once more. A picture that Music gave of the track within the hour stays the answer. The helper's log says once for each track which it was, by the track's number: "The cover of track-… came from Apple, by the number of its album. Music was not asked for its picture." A picture of the listener's own that such a track has in Music is not shown then. A track with its file at the Mac has its picture from Music in every case.
- **For a picture that is Music's, Music is asked only when the track has played for five seconds,** and not within two seconds of the track's end. Asked for the picture of a track it had only just begun, Music stopped answering every program for a minute, twice on the Hi-Fi Mac. [The plan](PLAN.md#hardening-for-a-mac-with-nobody-at-it) has what was seen. Since Dec 25, 2026 it is how long the track has played without a break that counts, and not where it stands: one that was moved along, or paused and taken up again, starts from nothing.
- **For a track that Music streams from the account's cloud library it is 15 seconds,** since that day. With the five seconds in place Music stopped answering twice more, each time for such a track, and [the plan](PLAN.md#a-station-to-begin-with-and-the-pictures-that-stop-music) has the counts. Music is asked for nothing of its picture while it does not play, nor within five seconds of a handset's hello or of a command.
- **After Music stopped answering over a track's picture,** it is not asked for that track's again for ten minutes.
- **A command that waits for its turn goes before any picture.**
- **The last picture Music gave of a track of the library is kept in the helper's memory,** 40 of them and 12 MB together at most, and is the answer at once where Music is not to be asked.
- **Music is asked once for such a picture, however many handsets ask for it,** since the afternoon of Dec 25, 2026. For an hour after Music gave it, it is the answer to every request for that track's picture, at whatever size and from whichever handset, with no wait. A picture that the listener changes in Music is had once that hour is over and the track is asked about well into it. A helper built before asks Music again at each request that comes when Music may be asked, and so twice for a track with two handsets connected.
- **A request that comes sooner is kept, and answered when the track is that far in.** A handset asks for a new track's picture the moment the state names it. It has the picture some five seconds into the track, in the one answer. A request is kept eight seconds at most, and only while the track goes on playing. So an answer to `artwork` may take eight seconds where it took under one. For a track of the cloud library the first request comes too soon to be kept, and is answered at once that there is no picture. The app asks again 2.5 seconds after that answer and 8 seconds after the next, and that third request is answered with the picture about 15 seconds into the track.
- **Otherwise the answer is `badRequest`, "There is no picture for that."** That is for a `ref` that is not the playing track's, a track that is paused or stays at its start, one about to end, one Music has no picture for, one it stopped answering over within the last ten minutes, and a request that would be kept longer than eight seconds. The words are the same for each. The helper's log says which it was, once for each track and reason. A handset that asks again later has the picture then, if Music has one.
- **While Music is not answering** the answer is `musicTimeout` at once, as for every request that goes to Music.

### The words of a track

For a page that shows the lyrics as the track goes on. The three sessions agreed on the form on Dec 27, 2026. On the morning of Dec 28 the owner said yes to the helper asking LRCLIB for them, [a free service on the web](https://lrclib.net), for the tracks of the owner's own library too.

```json
{"type": "lyrics", "id": 53, "ref": "track-4102", "ask": ["lrclib"]}
```

```json
{"id": 53, "ok": true, "lyrics": {"from": "lrclib", "credit": "Lyrics from LRCLIB", "lines": [
  {"at": 12.4, "text": "This line is made up"},
  {"at": 17, "text": ""},
  {"at": 26.5, "text": "And so is this one"}]}}
```

- **`ask` is the listener's yes.** It names the services that the helper may ask, and `lrclib` is the only one there is. LRCLIB is told the title, the artist, the album and the length of the track, and which program asks, since it requires that of every one: `User-Agent: RateCue Remote Helper v<version> (https://github.com/troylefevre65/RateCue-Remote)`, the same from every Mac that has the helper. It is told nothing else: no number of Music's or of Apple's, no cover, and nothing of the Mac or the listener. The address in that line has the name of the project's GitHub account in it, so for the one whose account that is, the last does not hold. It sees the address that the request comes from, as any site does. A remote asks its listener once, keeps the answer, and sends `ask` after a yes alone.
- **Without `ask` nothing leaves the Mac.** The answer is `lyricsNotAllowed`, and a remote then asks its listener. What the helper has already it gives to every remote. A name in `ask` that the helper does not know is passed over.
- **`ref` is the `artwork` the state gives for the track that plays,** handed back unchanged, as for [the star](#the-star). When Music has gone on to another track the answer is `wrongTrack`, and so it is when Music goes on while the words are being looked up.
- **That name can be another song's later.** It has a number of Music's in it, and Music gives its numbers anew when it is opened again. On the Hi-Fi Mac one number was a song on Dec 25 and 26, 2026, and another song on the evening of Dec 27, with Music opened again in between. So whoever keeps the words of a track keeps them by its title, its artist and its album too, as the helper does.
- **`at` is where in the track a line begins, in seconds.** Every line has it, or none has. The lines come in that order, and two may begin at once.
- **A line with a time and an empty `text` is a stretch with no singing.** Among lines without times it is the room between two verses.
- **`lines` is empty where no words are known for the track.** That is an answer and no error. It is empty as well where the service says that nothing is sung in the track, and `instrumental` is then true.
- **`from` says who had the words,** for a program to read. `credit` is there where somebody is to be named, and has the words that a remote shows beside the lyrics.
- **Music is asked for nothing.** The track is the one that the helper's last look at Music found. So the words can come as soon as the state has named the track, and while Music is paused.
- **One asking is for all the remotes, and for a day.** The helper keeps in its memory what the service said of the last 200 tracks, and where it said that it has no words as well.
- **`lyricsUnavailable` has `retryAfter`,** in seconds, where the service gave no answer or said that it is asked too often. The helper leaves it alone for that long, whoever asks and whatever plays: ten seconds, or as long as the service said. A helper that has nobody to ask gives the same answer without `retryAfter`.
- **A remote waits 30 seconds.** The words of twelve well-known songs took 0.4 to 0.7 seconds each when LRCLIB was tried at the development Mac on Dec 28, 2026. Where it has no record of a track, the helper asks once more without the album, then without what stands in brackets in the title, and then under the first of the track's artists alone, where it names several. It puts no further question once the track has taken 20 seconds. Of eleven well-known songs by two artists or more, tried that day, nine were found as they are named, one without its album, and one under the first of its six artists.
- **The helper's log has how many lines came and how long that took,** with the track by its number. It has no title and none of the words.
- **A helper built before Dec 28, 2026 answers `badRequest`,** "The helper does not know the request …".

### Shuffle

Music has one shuffle, a setting that stays as it was last set. A playlist can be asked for shuffled, the state says how the setting stands, and it can be turned on and off.

```json
{"type": "playShuffled", "id": 30, "item": {"source": "playlist", "playlistId": "00000000000000AB"}}
{"id": 30, "ok": true}
{"type": "play", "request": 30, "stage": "starting"}
{"type": "play", "request": 30, "stage": "playing"}
```

- **`playShuffled` plays a playlist in an order of Music's making,** from a track Music picks. The helper turns Music's shuffle on and has Music play the playlist. Neither the helper nor the handset makes an order. `item` is a playlist's reference, and anything else is answered `badRequest`.
- **It is answered as `play` is:** accepted at once, with `play` events after it that name the request. It takes the place of a choice under way, and is refused in the same words for the same reasons.
- **It is a request of its own, and not a field of `play`.** A helper built before Dec 22, 2026 answers `badRequest`, "The helper does not know the request …", and sends Music nothing. Such a helper would have passed a field over and played the playlist in its own order, while the handset called it shuffled.
- **Every `play` keeps its order.** When Music's shuffle is on, the helper turns it off before it plays what a `play` chose, and leaves it off. So a playlist chosen with `play` goes on in its own order, and a track of a catalog album, which is reached by starting the album and going on in the album's order, is reached. This undoes a shuffle that someone turned on at the Mac. Until that day a track chosen while Music's shuffle was on was not reached: Music started the album where it liked.
- **A playlist is looked at once more when it has begun.** Music's shuffle is a setting for its library. While a station or an album of Apple Music plays, and after a stop, Music says that its shuffle is off, whatever the setting is. A playlist chosen then can begin in the other order than the one asked for. Music says how the setting stands once the playlist has begun, so the helper compares it then with what was asked, by `play` or by `playShuffled`. Where they differ it sets it and begins the playlist once more, and it does so once. A handset is told `starting` and `playing` one time each, as ever. The start takes a second or two longer, and a moment of the track it began with may be heard. Up to helper 0.3.11 such a playlist played on in the wrong order.
- **With nothing to play,** which is a playlist with no tracks or one Music no longer has, shuffle is not touched.
- **The state says how it stands,** in `music.shuffle`, as Music says it: it is false while a station plays, whatever the setting is. The field is absent when Music was not read, and from a helper built before that day. After a playlist played shuffled it is true until the next `play`.
- **A choice ends a repeat of one track.** Music's repeat is a setting too, and at One a track that ends begins again, whatever was chosen: a playlist shuffled from a handset then plays one track without end. So when Music's repeat is at One, every `play` and `playShuffled` turns it off before Music is stopped, once there is known to be something to play. A repeat of everything is left as the listener has it, and so is no repeat. It is one setting in the helper, and the owner's to say.
- **The state says how Music's repeat stands,** in `music.repeat`: `off`, `one` or `all`. The field is absent when Music was not read, and from a helper built before Dec 23, 2026.
- **`repeat` sets it,** with `mode`, and changes nothing else. A `state` event follows. It waits its turn behind a play sequence, as `shuffle` does. The app has a mark that sends it since Dec 24, 2026, and no phone had sent it by then.
- **`shuffle` turns it on or off,** with `on`, and changes nothing else. A `state` event follows. While a play sequence is under way the request waits its turn behind it, and does not end it. The app has a mark that sends it since Dec 24, 2026, and no phone had sent it by then.
- **A setting that Music lets go by is refused in words.** While a station plays Music leaves its shuffle off, whatever it is sent, and gives no error for it. So after a `shuffle` or a `repeat` the helper asks Music how the setting stands, at once and for a second at most, since Music goes on giving the one before for a moment. Where it is not as asked by then, the answer is `playFailed`, "Music leaves its shuffle off while this plays." or "Music leaves its repeat as it is while this plays." With no track on, both end in "while nothing plays." The state stays as it was, and a handset shows the words, so that a tap on a mark is not left without an answer. Up to helper 0.3.11 the answer was `ok`. Neither is sent into an alert of Music's, as a `transport` is not. On Dec 26, 2026, on the Hi-Fi Mac, Music let a repeat go by as well while a station played, and it took a shuffle while an album of Apple Music did.

**What has been run.** Music on the Hi-Fi Mac was asked how its shuffle stands, by the helper's own script, on Dec 22, 2026, and answered. On Dec 23 the helper there played a playlist shuffled, and Music's shuffle was on three seconds after. On Dec 24 the owner chose a playlist of 129 tracks shuffled from the phone, through the helper released the evening before: Music's own log has its shuffle set, the track begun with another lined up after it, and, when that track ended, the next begun with no command sent. By 4:01 PM Music had begun 74 different tracks of it. Two came a second time, one of them because the listener had gone back. The repeat of one track was set and read back at the development Mac on Dec 23, with nothing played. On Dec 25 a playlist chosen after a station, in its own order, played shuffled there five times of five, since Music's setting was on and Music had said it was off. Set and begun again by hand, it played in its order. The setting holds from one play to the next, a station between them or not. On Dec 26 the helper's own code began such a playlist again there, by a build of `main`, and it played in its order. [The plan](PLAN.md#shuffle-for-a-playlist) has the trials. Not seen: a repeat of one ended by a choice at the Hi-Fi Mac. The phone read shuffle as off for ten seconds after one `playShuffled` on Dec 23, and the same may be why.

### The star

Music lets a listener mark a track as a favourite, with a star. The state says whether the track that plays has the mark, and one request sets it or takes it off. It is the one thing in the protocol that changes the listener's library.

```json
{"type": "favorite", "id": 40, "ref": "track-4102", "on": true}
{"id": 40, "ok": true}
```

- **The state says how it stands,** in `track.favorite`, true or false. It is Music's `favorited` for the track, read in the same look as its title. The field is absent when Music did not say, and from a helper built before Dec 24, 2026. A handset shows no star then.
- **`favorite` sets it,** with `on`, for the track that plays and for no other. `ref` is the `artwork` the state gave with that track, handed back unchanged. It names the track, and the helper marks nothing unless Music is still on it.
- **A tap that arrives late marks nothing.** When Music has gone on to another track the answer is `wrongTrack`, "Music has gone on to another track. Nothing was marked." With no track at all it is `wrongTrack`, "Music has no track to mark. Nothing was changed." Music is asked twice which track it is on: by the helper before anything is sent, and again in the one script that sets the mark.
- **The reply says that Music took it.** A `state` event follows, with `favorite` as Music then gives it. A handset fills its star from the state, and not from its own tap or from the reply.
- **What plays goes on.** The request waits its turn behind a play sequence, as `shuffle` does, and ends none.
- **Nothing is sent into an alert.** While Music shows an alert on the Mac's screen the answer is `playFailed`, in the words a play is refused in then. Music would keep the mark and make it when the alert is closed, however late.
- **`ref` must be a track's name from the state.** The name of a cover from a list is not one. Without it, or without `on`, the answer is `badRequest`. A helper built before that day answers `badRequest` to the request itself.
- **It changes the listener's library, and the account with it.** The mark is the listener's own, as a star set at the Mac is. What else Music does with it has not been seen: whether a marked track of the catalog is added to the library, which Music has a setting for, as recalled, and how soon the mark reaches the account's other devices.
- **Only the track that plays.** No request marks a line of a list, an album, an artist or a playlist. There is no rating, and nothing for Music's Suggest Less.

**What has been run.** The helper's tests, against a stand-in for Music: the mark set and taken off, a late tap refused with Music told nothing, an alert, and a handset that sets the star over a connection and sees the state say so. On Dec 24, 2026 a build of the helper at the development Mac read `favorite` for a playing track of the catalog, false, and for a playing track of the library, true, and Music's own answer was the same each time. At the owner's word, the same afternoon and at that Mac, the request was put to Music through that build, with a favourite track of the library playing. `remotectl favorite off`, which connects and asks for the state first, was answered in 0.9 s. Music itself said at once that the mark was gone, and the state said so when looked at 1.5 s later. `favorite on` brought the mark back the same way, in 0.8 s. The track played on throughout. The library had 31 tracks, 27 of them favourites, and 13 playlists before, and the same after. Not seen: a mark for a track of the catalog that is not in the library, and whether Music then adds the track. A track that was not a favourite to begin with. The mark on another device of the account. The refusals against a real Music, which the tests alone have run. And any of it from a handset, or at the Hi-Fi Mac.

### Add to a playlist

The track that plays can be added to one of the listener's playlists. It is the second thing in the protocol that changes the listener's library, after [the star](#the-star), and the owner asked for it on Dec 24, 2026.

```json
{"type": "addToPlaylist", "id": 42, "ref": "track-4102", "playlist": {"source": "playlist", "playlistId": "00000000000000AB"}}
{"id": 42, "ok": true}
```

And for a track of Apple Music that was not in the library, which Music has now put there as well:

```json
{"id": 42, "ok": true, "addedToLibrary": true}
```

- **`playlists` says which playlists take a track,** with `takesTracks` true on the line. Those are the playlists the listener fills by hand. A playlist Music fills by a rule of its own has no such field, and neither has any line from a helper built before that day: a handset offers only the playlists that have it.
- **`addToPlaylist` adds the track that plays, and no other,** to the playlist named. `ref` is the `artwork` the state gave with the track, handed back unchanged, as for the star. `playlist` is the `item` of a line of `playlists`, handed back unchanged.
- **A tap that arrives late adds nothing.** When Music has gone on to another track the answer is `wrongTrack`, "Music has gone on to another track. Nothing was added." With no track at all it is `wrongTrack`, "Music has no track to add. Nothing was changed." Music is asked twice which track it is on, as for the star.
- **A track the playlist has already is not added again.** The answer is `notAdded`, "The track is in that playlist already. Nothing was added." Music's own window asks the listener whether a second copy is wanted, and a handset has nobody to ask.
- **`notAdded` is also the answer** for a playlist Music no longer has, for one it fills by a rule, and when Music would not add the track, with Music's own error number in the words. An error of Music's to the add is not taken for that by itself: the helper looks into the playlist once after it. A playlist that does not show the track is answered with `notAdded`, and one that shows it as added. Where Music does not say what the playlist has, the answer is `notConfirmed`, "Music gave its error -609 when it was told to add the track, and then did not say whether the playlist has it. Look there before adding it again."
- **Nothing is added on a guess,** with every helper after 0.3.18. Where Music gives an error to the question whether the playlist has the track, or what its library has of it, the answer is `notAdded` and nothing is added. The helper up to 0.3.18 went on and added it.
- **And what was added is looked for.** Music gives no error for some things it does not do. So the helper looks for the track in the playlist, for two seconds, before it says that it is there. Where it is not, the answer is `notConfirmed`, "Music was told to add the track and gave no error, and the playlist does not show it. Look there before adding it again." Where Music did not answer that question it says so in the place of the playlist. So the words tell an add that was not begun, which end with "Nothing was added.", from one that cannot be confirmed. The code tells them apart as well: `notConfirmed` for the second, and `notAdded` or `musicTimeout` for the first. That is with every helper after 0.3.18 too.
- **A track of Apple Music that is not in the library goes into the library first.** Music's scripting adds no track to a playlist from outside the library: it answered with its error -10006 on Dec 24, 2026. So the helper asks Music to put the track in the library, looks there for the track with its title, artist and album that was not there before, and adds that one to the playlist. The reply then has `addedToLibrary` true, so that a handset can say so. A reply without the field means that the library was not added to. Music does the same at the Mac for a track that is added to a playlist, unless a setting of its own is turned off, as recalled. The helper does not read that setting.
- **A track that plays from Apple Music and is in the library already** is added as the library's own track, and nothing is asked into the library. It was seen for a track the trial had just put there. A track that was starred is one such, since Music puts a starred track in the library by itself.
- **It is known by its title, its artist, its album and its length,** with every helper after 0.3.18. Two editions of a track can share the first three, as an explicit one and its clean one do, and up to 0.3.18 the first that Music named was taken. Music's scripting tells nothing else of a track that plays from outside the library: asked at the Hi-Fi Mac on Dec 28, 2026, it gave no number, no disc, no year and no lasting identifier. By that Mac's records, 56 songs had played both from the library and from outside it since Nov 27. For 54 of them the two lengths were within 0.002 seconds, and for the other two one length was cut to whole seconds. Editions under the same words were 0.047 seconds or more apart, in eight pairs. So:
  - **Within a hundredth of a second** it is the same track, and that one is added.
  - **Of another length** it is another edition, and is left alone. The track that plays is then asked into the library beside it.
  - **One that the helper asked into the library itself** is known again for as long as it plays, whatever its length says: it is the one that was not there before.
  - **Where more than one fits, or a length is in whole seconds or not known,** nothing is added. The answer is `notAdded`, "The library has 2 tracks with this title, artist and album, and Music does not say which of them plays. Nothing was added. It can be added at the Mac." With one it says "a track", and that Music does not say whether that is the one that plays.
- **That reply takes some seconds.** Music had the track in the library about four seconds after it was asked one time, and between five and six another, and the reply comes when the playlist has it: 6.4 seconds after the request the time that was measured. The helper waits 12 seconds and no longer. Then the answer is `notAdded`, "Music was asked to put the track in the library, and it was not there after 12 seconds. Nothing was added to the playlist. Asking again adds it once Music has it." A handset keeps the request waiting that long. While the helper waits, the Mac's other commands wait their turn behind it, and one that has waited more than five seconds is refused as `musicTimeout`. What plays goes on.
- **When the track was asked into the library and is in no playlist for it,** the words of the refusal end "Music was asked to put the track in the library, and that was not undone." The helper takes nothing out of the library.
- **The reply says that Music added it.** The helper lets go what it had read of that playlist, so the next `playlist` for it has the track, and what it had read of the library when the track went in there. No event follows: the state has nothing of playlists.
- **What plays goes on.** The request waits its turn behind a play sequence, as `shuffle` does, and ends none.
- **The helper's log has a line for each addition, and for each that was refused,** since Dec 25, 2026: the track by its number, how long Music took over it, whether it went into the library first, and why it was refused. The Mac's other commands waited for that long. So "track-… was put in the library and added to a playlist, in 6.4 s." No title and no playlist is named.
- **Nothing is sent into an alert.** While Music shows an alert on the Mac's screen the answer is `playFailed`, in the words a play is refused in then.
- **It changes the listener's library, and the account with it.** The playlist is the listener's own, on every device of the account, and so is a track that went into the library for it.
- **Only the track that plays, and only added.** No request makes, renames or deletes a playlist, takes a track out of one, or adds a line of a list.

**What has been run.** The helper's tests, against a stand-in for Music: a track added and the playlist read again with it, a second tap refused, a late tap, a playlist filled by a rule, a playlist that is gone, a Music that will not add, and an alert. On Dec 24, 2026 a build of the helper at the development Mac listed that Mac's playlists from the real Music, with nothing played and nothing changed: 12 playlists, four of them taking a track, which are the four Music itself says are not filled by a rule.

**Run against the real Music, at the development Mac on Dec 24, 2026, at the owner's word.** Each time a scratch playlist was made by Music's scripting, and it and what had gone into the library for it were taken away afterwards: the library had the same tracks, by their identifiers, before and after, with 33 tracks, 29 favourites and 13 playlists.

- **At 5:51 PM, the build without the way through the library.** A track of the library was added in 1.2 seconds, and Music had it in the playlist at once. Asked again, it was refused as there already, in 0.9 seconds, and the playlist still had one track. A track of Apple Music that was not in the library, which Music calls a `URL track`, was refused both times with Music's error -10006, and neither the playlist nor the library changed.
- **At 5:53 PM, Music's scripting by itself.** Asked to copy that playing track to the library, Music took it and gave nothing back. About four seconds later the library had a new track, of the kind Music gives a track of Apple Music in the library, and not a favourite. It has another identifier than the track that plays, which stayed a `URL track`. From the library Music added it to the playlist. Asked to copy the playing track to the library's own playlist instead, Music refused with -10006.
- **At 5:57 PM, the build with the way through the library.** The same track of Apple Music, out of the library again, was added: `ok` with `addedToLibrary`, 6.4 seconds after the request. The playlist had the library's new track, and the track went on playing. Asked again, it was refused as there already, in 0.9 seconds, and nothing more went into the library. Then a track of the library was added in under a second, with no `addedToLibrary`, and the playlist had two tracks.

Not seen: any of it at the Hi-Fi Mac or from a handset, which has not sent the request. Not seen: a library of many thousand tracks, where the look for the track by its words may take longer. Not seen: a track whose words in the library differ from the words it plays under, which would not be found, and would end as the 12 seconds' refusal. Not seen: Music with its own setting for this turned off. Not built: a way that does not keep the Mac's other commands waiting while the library is awaited.

### Play Next

Puts one track after the one that plays, and what Music had lined up goes on after it. It is Music's own Play Next, chosen for the track in Music's window.

```json
{"type": "playNext", "id": 31, "item": {"source": "catalog", "albumId": 193085545, "trackId": 193085790}}
{"id": 31, "ok": true}
```

- **`item` is a reference to one track,** handed back unchanged: a catalog track, a track of the library, or a track of a playlist. A playlist's track is taken as the track alone, and not as the playlist from there. An album, a playlist or a part of the library is answered `badRequest`.
- **`ok` true says that Music showed the track and took Play Next for it.** Nothing that plays is touched: no stop, no play and no skip is sent. No `play` event follows, and the state does not say what is lined up. [Up Next](#up-next) does.
- **It is a request of its own, and not a field of `play`.** A helper built before it answers `badRequest`, "The helper does not know the request …", and sends Music nothing. Such a helper would have passed a field over and played the track at once.
- **Something has to be playing, or paused on a track.** With nothing to put it after, the answer is `playFailed`, and Music is sent nothing.
- **How it is done.** Music's scripting has no command for its queue. So the helper has Music show the track, by the link the play sequence uses for a catalog track and by Music's `reveal` for a track of the library or of a playlist. It then chooses Play Next from the menu that Music's list of tracks has for the selected row, through Accessibility. Music comes to the front while the menu is open, and the application that was in front is brought back after. So Music's window shows the track afterwards, and a person at the Mac sees it happen.
- **The row is checked before anything is chosen for it.** It is the track's when it has the track's title. Music lists the tracks of a classical work under the work's name, and their rows have only what follows it: Apple's search has "Symphony No. 1 in C Major, Op. 21: II. Andante cantabile con moto (Live)", and the row has "II. Andante cantabile con moto". Such a row is the track's when it has the track's time as well, to within a second, because the same words stand in many works. Where no time can be compared, it must not have been selected with that name before. An album can have two tracks of one name and one time. So the row the helper found last is the track's it was found for and no other's, for as long as it shows that track, and the helper waits for Music to go to another. Up to helper 0.3.11 the whole title is looked for, and a track listed so is answered `playFailed`, "The track did not come up in Music's window." After the name of a track that Apple marks as clean or as explicit, the row has that mark as a picture in the same text. It is set aside. Up to helper 0.3.13 it is taken for a part of the name, and each such track is answered in the same way.
- **It waits for a quiet keyboard at the Mac.** Whatever is typed while Music is in front goes to Music. On Dec 23, 2026, on the Hi-Fi Mac, three key presses meant for another program reached Music in the 1.2 seconds it was in front, and one was the Space bar, which paused the music. So the helper brings Music forward only once no key has been pressed at the Mac for 1 second, and waits up to 2 seconds for that. When somebody keeps typing it brings nothing forward and answers `playFailed`, in words that say so. The wait makes a stray key less likely and cannot rule it out: the helper has no means to hold a key back.
- **It needs a second permission at the Mac,** which macOS calls Accessibility. Without it the answer is `musicRefused`, in words that say where it is given, and Music's window is left as it was. [Installing the helper](INSTALL.md#musics-window-for-play-next) has the steps.
- **It takes seconds, and is answered when it is done.** The helper waits up to 6 seconds for the track to come up in Music's window, 2 for the keyboard to be quiet, 2 for Music to come to the front, 2 for the menu and 1 for it to close. That is 13 seconds at most. A handset waits 13 seconds or more for the answer. A request that got no answer may have been taken.
- **A track Music has no file for is refused,** with `playFailed` and the words `play` has for it, before Music's window is changed. On Dec 23, 2026, on the Hi-Fi Mac, the helper chose Play Next for two such tracks, answered `ok`, and Music put nothing next.
- **What could not be done is said in `message`,** with `playFailed`: the track did not come up in Music's window, a menu was open there already and was left alone, somebody was typing at the Mac, Music's menu had no Play Next to choose, Music has no file for the track, or Music no longer has the track. The menu's item is found by its English name, so a Music in another language is answered in the third way.
- **While a play sequence is under way** the answer is `playFailed`, "Music is still starting what was chosen. Ask again when it plays.", at once.
- **It can make the music louder at once,** and a remote asks before it sends such a request: [what a remote asks first](#what-a-remote-asks-first). The helper does not ask, and answers every request alike.
- **Of two tracks put next, the later plays first,** going by [Apple's guide to Music](https://support.apple.com/guide/music/queue-your-songs-musb1e6d1c76/mac), in which Play Next adds to the beginning of the queue. That was not tried.

**What has been run.** On the Hi-Fi Mac on Dec 22, 2026, by hand through Accessibility and not by the helper, a catalog track was shown by its link and Play Next was chosen from its row's menu, while Music was paused on a track. Music stayed paused where it was. When the listener went on, that track played to its end, the track put next began, and after it came a track of another album than its own. Looks at Music's position, 1.4 seconds apart, showed no break at either change, and could not have shown one shorter than half a second. The helper's own code for it ran against Music there on Dec 23: Music came to the front, which is where the key presses of that evening went, and for the two tracks tried of the library and of a playlist, which were tracks with no file, the helper answered `ok` and Music put nothing next. On Dec 24 the owner put a track next from the phone, through the helper released the evening before, while Music played: Music's own log has the Play Next and one item put into its queue. Which kind of track it was is not known, since the helper's log names no request. On Dec 25 the released 0.3.11 put a track of the library next there, one that streams from the cloud library, at the word of `remotectl`. Sent on to the next track, Music played that one, by the title and the album its Remote service gave. On Dec 26 the released 0.3.11 put a track of an album next there in 2.5 seconds. It refused a track of a classical album each of three times, for which the row is checked as above since then. The same evening the released 0.3.13 refused a clean track seven times, and the picture is set aside since. Not seen: a row known by the name of a movement, a clean or an explicit track put next by the helper, what is heard at the change, a track of a playlist that Music can play, known as such, the menu with Music behind another application, and a second track put next.

#### What a remote asks first

Music can turn a station's track down by itself, and a track put next ends that at once, for the one that is playing too. Music's log at the Hi-Fi Mac has it four times. On Dec 26, 2026 it went from 57.9% to 100% within a second, which is 4.7 dB, with a track that a remote had put next, and from 72.9% to 100%, which is 2.7 dB, with one put next by hand. On Dec 27 it went from 70.8% to 100%, which is 3.0 dB, and on Dec 28 from 86.6% to 100%, which is 1.2 dB, both again with one that a remote had put next. The first was heard. From a track at 32%, the lowest level seen, it would be 9.9 dB by arithmetic, and for that an amplifier gives about ten times the power. At a high volume that is a risk to speakers and to ears. The owner asked on Dec 27, 2026 that a remote says so first.

- **A remote asks before it sends `playNext`** where `music.soundCheckLevel` is 89 or less, which is a rise of 1 dB or more: 20 times the decimal logarithm of 100 divided by the level. It says the rise in whole decibels. "Cancel" is ready to be chosen, and sends the helper nothing.
- **At 90 or more it does not ask.** An album and a playlist stand at 100, and so does a station's track once a track has been put after it.
- **Without a level it asks where `music.station` is true,** and says that the music may get louder, with no number.
- **When somebody chooses to go on it looks once more,** since another track may play by then. It asks again where the rise is greater than it said, or can no longer be told.
- **The words and the numbers are one rule for all the remotes,** and [its examples](Protocol/rules/louder-next.json) are what their tests read. `remotectl choose-next` goes by it too: with nobody at a terminal to answer it sends nothing, and with `--louder` it says it and goes on.
- **What is not asked about.** A track put next in Music's own window is not the helper's to stop. The station's next track after one put next can begin at full level, and is turned down some way in: after 0.4 to 1.4 seconds, by 5.0, 5.5 and 7.0 dB, the three times that was seen. And whatever is chosen to play after a station begins at its own level, which can be louder than the station was.
- **Not known:** what a track put next does with Sound Check turned on in Music's settings, how a paused track goes on after it, and what comes of it while Music fast forwards or rewinds. Nobody has seen any of them. A remote asks there all the same, and with Music paused it says "may".

### Up Next

What Music has lined up after the track that plays, the next one first. It is Music's own list, the one Apple's Remote app shows, and it is read and not changed. A track that was [put next](#play-next) is in it, so it can be seen to be next without waiting to hear it begin.

```json
{"type": "upNext", "id": 45}
{"id": 45, "ok": true, "upNext": {"from": "music", "more": true, "tracks": [
    {"title": "Take Five", "artist": "The Dave Brubeck Quartet", "album": "Time Out",
     "duration": 324.5, "artwork": "cover-193085545", "putNext": true},
    {"title": "So What", "artist": "Miles Davis", "album": "Kind of Blue", "duration": 562,
     "artwork": "words-a095e9867329d74a"},
    {"title": "Moanin'", "artist": "Art Blakey", "autoplay": true}
]}}
```

- **`tracks` has the next one first,** and 50 at most. `more` is true when Music has others after them. The track that plays is not among them. An empty list says that nothing comes after it.
- **Of a line only `title` is sure to be there.** It is in Music's own words, and empty for a track Music gives no title. `artist`, `album` and `duration`, in seconds, are there when Music gives them. Music gives the length in whole seconds at first, and more closely some seconds later. A track with no words at all, at a place that no part of Music's queue has, is left out since helper 0.3.9: Music gives one such for a moment while it lines up what was chosen.
- **`artwork` is the name of the line's cover,** to ask [`artwork`](#the-picture) for, as on a result. It is one name for all the lines of an album. [The covers of Up Next](#the-covers-of-up-next) has which lines have one, and what the helper does when it is asked for. In the helpers released before that change it is there only for a track of an album the helper has looked up, to list it, to play from it or to put a track of it next.
- **`putNext` is true for a track that somebody put in Music's queue by itself,** from a remote or at the Mac. Music does not say who did. Of several, the one put there last is first, as Music plays them.
- **`autoplay` is true for a track that Music picked itself,** to go on with when what was chosen has ended.
- **`from` is `music`,** which says whose list it is. A helper that had only its own account to give, of what it had Music line up, would say `helper`. None does.
- **A line has no reference.** It is shown, and cannot be played or put next from here.
- **Music is asked each time,** and not through its scripting. So the answer waits for no other request, and comes while a play sequence is under way.
- **No event says that the list has changed.** A handset asks when it has reason to: the track has changed, a track was put next, or somebody opens the list. On the Hi-Fi Mac on Dec 25, 2026, Music had a track in its order 0.6 seconds after Play Next was pressed. At the development Mac that evening Music's list had the track 0.11 and 0.17 seconds before the helper answered `playNext`, and a list asked for after that answer had it, both times. So a list asked for right after the answer to `playNext` has had the track whenever that was looked at, and a handset that does not find it there asks once more a second later.
- **Paused or stopped, Music gives the same list.**
- **Refused** with `musicNotRunning` when Music is not open, with `musicNotPaired` when Music does not know the helper yet, and with `upNextUnavailable` when Music did not say. A helper built before Dec 25, 2026 answers `badRequest`.

**How it is done.** Music's scripting has no queue. Music has a service of its own for remotes, which Apple's Remote app controls it by, and which is known in public as DACP. Apple has not published it. The helper asks that service, on the Mac's own loopback, for the list, and for [the playing track's picture](#the-picture) where Apple has no cover for it. Since Dec 26, 2026 it also has that service go straight to a track that a remote chose, in what it has just had Music line up: a [track of an album](#6-events) or [of a playlist](#what-plays-from-these-lists). That is the one thing it changes by it. For [the covers](#the-covers-of-up-next) it also asks it for the tracks of the library, and otherwise for nothing. Music's window is not touched, and Music does not come to the front.

#### The covers of Up Next

The owner asked on Dec 26, 2026 for a cover on every line, and said yes the same evening to what goes to Apple for them: the artist and the album of a track of Apple Music, and for a track of the library its album's number in Apple's store. This is how the helper has them, since 0.3.14.

- **Music's list has no cover and no number of Apple's for a line.** It has the title, the artist and the album, and a count of its own for each line.
- **A line of Apple Music is named by its words:** `words-` and sixteen digits, 0 to 9 and a to f, made of the artist and the album. They cannot be read back out of it. The same album has the same name after the helper was started again, so that a handset may keep a cover under it. A line with no artist or no album has no name.
- **A track of the listener's library is named by its album's number in Apple's store,** as a search's results are: `cover-193085545`. Music's Remote service gives that number with each track of the library, for 252 of the 255 at the Hi-Fi Mac, all in one answer within 7 milliseconds. The helper asks for it with the first list that has a line, or for the picture of a track that streams from the cloud library, and keeps it for an hour. Before that it asks again for a track of the library that was not there at the last asking, once a minute at most, and more seldom while Music gives none.
- **A list waits a second for that at most.** The numbers come for the whole library at once, and a large one may take Music long. When they are late, the list comes without the names that need them, and the next list has them.
- **A track of the library whose album has no number there has no name,** and neither has any line while Music has not said what is in the library: it may be one of the listener's own. A line that a station plays, and that the listener has, is taken for the library's by its title, artist and album.
- **Nobody is asked for a cover before a handset asks for it.** The list itself comes as before.
- **For a name of words the helper then asks Apple's search service,** in up to three ways, each when the one before gave nothing:
    1. for the artist and the album, as [for the playing track](#the-picture).
    2. for the album by its name alone, and for the songs of the albums of that name, five at most. The one that has the song by that artist is the line's. A film's music is mostly by "Various Artists", and no search has it by one of them.
    3. for the artist, and the list of the artist's albums.
- **The title is not sent.** It is held against the songs that come in the second way, at the Mac.
- **For a name by number it asks for the album by that number,** and for the others of the list whose covers it does not know in the same question, up to a hundred. So a playlist whose every track is of another album costs one search and not fifty.
- **What was found is kept, and so is that a way gave nothing.** A cover that was put off half way is looked for from there on. When the track comes to play, its cover is there at once, unless the artist has two albums of that name: then the playing track is asked for by its title too, as before.
- **After the helper was started again** it does not know what a name of words stands for. It asks Music for its list once more, and has the line from there. For a line that is no longer in it the answer is `badRequest`.

**Music tells the list to the remotes it knows, and has to be told of the helper once.** `musicPairing` is for that. A remote may send it as well as the Mac, so that a handset can show the passcode, as Apple's Remote app does.

```json
{"type": "musicPairing", "id": 47, "open": true}
{"id": 47, "ok": true, "musicPairing": {"open": true, "added": false,
    "passcode": "4821", "name": "RateCue Remote", "seconds": 300,
    "how": "In Music, select RateCue Remote below Devices in the sidebar and type the passcode 4821. …"}}
```

- **With `open` true the helper makes itself known to the Music on its Mac.** Music lists it below Devices in its sidebar, under `name`. Somebody at the Mac selects it there and types `passcode`, within `seconds`. The handset says both in words. Asked for again while it is open, it is the same one.
- **`how` has what to do with the passcode, and what not to do,** in words for a screen. It is there while one is open, since helper 0.3.9. Music 1.7.3 quits unexpectedly when the OK it shows after the passcode is pressed with Return or Enter, and not when it is clicked. So whoever shows the passcode shows these words with it, or says the same in words of its own: type the four digits and nothing after them, click Music's OK with the mouse, and do not press Return. [The plan](PLAN.md#up-next) has what was read of it. With an older helper there is no `how`, and the handset has words of its own.
- **Without `open` it says how it stands,** and changes nothing. `open` is true while the helper waits. Once Music has taken the helper, `open` is false and `added` true. The helper says so when Music has let it in, so the list can be asked for at once. With `open` and `added` both false, none is open, and the last one came to nothing as far as the helper can say. A Music that quit over the passcode is not waited for, and may have stored the helper all the same: `upNext` then says `musicNotRunning` until Music is opened again, and gives the list after that.
- **With `open` false it is ended.** So it is after five wrong passcodes, and when its time is up. The passcode counts no more from then on. Music may list the helper for some seconds longer, or until an alert in Music is closed, because Music 1.7.3 can crash when a remote goes while somebody is at work in it. [The plan](PLAN.md#up-next) has that. Begun again in that time, it is the same row in Music, and takes the new passcode.
- **It gives nobody anything by itself,** which is why a handset may ask for it and may not ask for [a pairing of its own](#3-pairing). The passcode counts only when it is typed in Music at the Mac.
- **What Music is given is a key that the helper made,** and it knows the helper by it afterwards. The helper keeps it in `music-remote.json`, in its folder, which only its account can read. With that key a program on the home network could control that Music, as Apple's Remote app can. So it goes to no handset and into no log.
- **Nothing of it is on the network.** The helper announces itself to its own Mac alone, and listens for Music's question on the loopback alone.
- **Music knows twenty remotes at most,** by its own words, and forgets all of them when somebody chooses Forget All Remotes in its settings. `upNext` is then refused with `musicNotPaired`, and the helper is made a remote again as the first time.

**What has been run.** The helper's tests, against stand-ins for Music's service and for the person at the Mac: the list read and given, the refusals, a session that has ended, a Music that was opened again at another port, the passcode typed right and wrong, and the commands at the Mac. At the development Mac on Dec 25, 2026, Music 1.7.3 on macOS 27.3.1 was asked over the loopback with no pairing. It answered within 2 milliseconds, named the queue among what it supports, refused the queue for want of a session, and refused a made-up request in another way. The announcement was tried there as a kind that Music does not look for, and was found on that Mac alone. At the Hi-Fi Mac that day Music took a trial's program for a remote, by a passcode typed there, and gave it its list with one track lined up. The helper's tests read that answer. How Music names the parts of its list, by which `putNext` and `autoplay` are told, is from its program file. At the development Mac that evening Music took the released helper 0.3.8 for a remote, by a passcode typed there, and its list was read while an album played with two tracks put next, paused, and stopped. The helper's tests read two of those answers. [The plan](PLAN.md#up-next) has what was seen, and how Music quit over the passcode. Not seen: a track that Music picked itself, and more than 50 lined up.

**A request waits its turn with Music,** which the helper asks one thing at a time. `upNext` is the exception, since Music is asked for it in another way. Two rules keep a tap from being acted on late.

- A request that changes what Music does, which is `transport`, `musicVolume`, `shuffle`, `repeat`, `favorite`, `addToPlaylist`, `playNext`, `play` and `playShuffled`, is sent to Music within five seconds of reaching the helper, or not at all. One that has waited longer is answered `musicTimeout`, and a `play` or `playShuffled` already accepted gets its `failed` event with that reason. **The lookup of a track or an album of the catalog is part of the five seconds,** with every helper after 0.3.18. Where Apple's search service takes longer the lookup is given up, and the reason is `searchUnavailable`. That of a `play` or a `playShuffled` is given up too, as `replaced`, as soon as something else is chosen or a `transport` request comes. That of a `playNext` is not. Up to 0.3.18 the lookup did not count: it could take 15 seconds, and the track was then put next or played after the handset had stopped waiting. **What Music is asked before anything is changed is part of them as well,** with every helper after 0.3.18: how many tracks a playlist has, for one. The five seconds are held against once more before the first thing Music is told to do, and what has begun by then goes on.
- While Music is not answering, the helper sends it nothing but its own question about what is playing. That is from the first question Music leaves unanswered until the first it answers, and the state says it with `musicNotAnswering`. Every request of this table that goes to Music is then answered `musicTimeout` at once. A `library` or `playlist` request that can be answered from what was read before does not go to Music, and is answered.

In both cases `message` says that nothing was sent. A Music that has stopped answering acts on what it was sent when it comes back, a minute later at the longest seen, so the handset does not send a tap again by itself.

The handset does not send a `search` for every key pressed. It sends one when the listener submits, or when typing has paused for 400 ms. The helper keeps recent answers and may give one again.

### Opening Music

Has macOS open Music on the helper's Mac, for a listener whose remote says that it is not open. It is the one request that starts Music. Every other is refused with `musicNotRunning` while Music is not open, and Music stays closed.

```json
{"type": "openMusic", "id": 49}
{"id": 49, "ok": true}
```

- **`music.canOpen` in the state says that it can be asked for.** It is true while Music is not open, and is absent otherwise. An older helper never gives it, and answers the request `badRequest`.
- **`ok` true says that macOS was asked to open Music and has not refused.** It comes with macOS's word that Music is open, or after 5 seconds without one. It does not say that Music can be used yet.
- **The state says how Music stands.** `music.running` is true as soon as macOS says that Music is open, with the notice `musicNotAnswering` until Music has answered a look. That state can come before the reply. Music took 71 seconds to answer on the Hi-Fi Mac, so a remote says that Music is starting, and not that something is wrong.
- **Music comes up behind what is in front at the Mac,** and is sent nothing. A choice that was refused before is not made up for: whoever wants to hear something chooses it once Music answers.
- **`musicNotOpened` is the refusal,** with words for the screen. The helper's log has macOS's number for the reason.
- **With Music open already** the answer is `ok`, and nothing is done.
- **Asked for again while Music is being opened,** by the same remote or another, macOS is asked nothing more, and every one is answered. The next asking is a new one when Music was opened and is gone again before it answered, which the state says with `canOpen`, and otherwise when Music is not there after 20 seconds. No event says that it did not come: the state goes on saying that it is not open.

**What has been run.** The helper's tests, against stand-ins for macOS and for Music: a Music that comes at once, late and not at all, one that answers nothing at first, one that is gone again before it answered, a macOS that refuses and one that says nothing, several remotes at once, and that nothing else a remote asks for opens Music. On the Hi-Fi Mac on Dec 26, 2026, with the helper's own code for it in a small program: another application came up behind the one in front, and Music was open by macOS's word 0.3 seconds after the asking. The helper released before, which looked at that Music meanwhile, had its first answer after 71 seconds. [The plan](PLAN.md#opening-music-from-a-remote) has what Music waited for. At the development Mac that evening a helper opened the real Music for `remotectl`: it came up behind what was in front, and answered 2 seconds after the helper's `ok`. Later a phone asked for it at the Hi-Fi Mac, with Music closed for half an hour: it came up in the same way, and answered 71 seconds after the tap. Not seen: a Mac with no screen, and a macOS that refuses.

### Apple Music's Home

Home is what Apple Music has picked for the listener whose account Music is signed in to at the helper's Mac: its picks, its mixes and what was played lately, in sections under Apple Music's own titles. The helper asks Apple for it from the Mac, with MusicKit, and passes on what comes. Before it stand the stations kept at the Mac, since Dec 25, 2026, which take nothing of Apple. A handset speaks to the helper and to nothing else.

```json
{"type": "home", "id": 34}
{"id": 34, "ok": true, "home": {"sections": [
  {"title": "Picked for You", "items": [
    {"kind": "album", "title": "Kind of Blue", "artist": "Miles Davis", "trackCount": 5,
     "item": {"source": "catalog", "albumId": 268443092}}]},
  {"title": "More Like Kind of Blue", "reason": "Because you played Kind of Blue", "items": [
    {"kind": "album", "title": "Blue Train", "artist": "John Coltrane", "trackCount": 5,
     "item": {"source": "catalog", "albumId": 724349101}}]}]}}
```

With a station kept at the Mac, and nothing from Apple:

```json
{"id": 34, "ok": true, "home": {
  "note": "Apple Music's own picks are not here yet: Apple does not know this helper. Nothing is wrong at the Mac.",
  "sections": [
  {"title": "Your stations", "kept": true, "items": [
    {"kind": "station", "title": "My Station",
     "item": {"source": "station", "stationId": "ra.978194965"}}]}]}}
```

- **The request has no fields.** It is the Home of the account that Music is signed in to at that Mac.
- **The stations kept at the Mac come first,** in a section of the helper's own, which has `kept` true beside its `title` and its `items`. The person at the Mac keeps a station there by the link Apple Music gives for it, with [a command](INSTALL.md#stations-for-the-remotes), under the name to show it by, and 20 at most. No request changes the list. Apple is asked nothing for them, so they are given with Home turned off, with Music closed, and when Apple gives no Home. With none kept there is no such section.
- **`note` says why Apple Music's part is missing,** in words for the screen, when the stations are given without it. It stands beside `sections`, and is absent when Apple Music's part is there. With no station kept there is nothing to give without Apple, and the refusals below are the answer.
- **Apple Music's `sections` are in its order,** each with Apple Music's `title`, a `reason` where it gives one, and its `items`. The words are Apple Music's and are passed on as they come, cut at 200 characters. A title may be empty. There are 40 of them at most, and 40 items in one. The names in the examples are made up.
- **An item has `kind` and `title`,** and `artist` where there is one: an album's artist, or whose a playlist is. It has `trackCount` where that is known. The kinds are `album`, `playlist` and `station`. A handset leaves out an item of a kind it does not know, so a helper may come to give more kinds.
- **An item has `item` only where the helper plays it.** For an album of the catalog it is the reference a search gives for that album, so that `album` lists its tracks and `play` plays it, with nothing new in either. For a station it is a reference that `play` takes, and [A station](#a-station) has the rest.
- **The helper gives the items it plays, and no others, unless it is set otherwise.** Those are albums of the catalog and, since Dec 25, 2026, stations. A playlist of Apple Music's is not offered by [the specification](SPECIFICATION.md), and an album of the listener's own library is found by no search. A helper set to name those too gives them with no `item`, and a handset shows such a line and sends nothing for it. A section with no item left in it is not given. So `sections` may be empty, which is an answer and not an error. [`replies.json`](Protocol/fixtures/replies.json) has both: `home`, and `homeWithWhatIsNotPlayed`. It has a Home with stations kept as well: `homeWithKeptStations`, and `homeWithKeptStationsAlone`, which has the `note`.
- **Nothing is asked of Apple until Home is turned on at the Mac.** The helper has a switch for it, off until the person at the Mac turns it on. While it is off, `home` is answered `homeNotAllowed`, in words that say so and that a search needs none of it, and nothing has been sent to Apple. A handset cannot turn it: [`homeLeave`](#on-the-helpers-own-mac) is for the helper's own Mac. Where a station is kept at the Mac, this refusal and those that follow come as the `note`, and the stations with it.
- **macOS's leave is looked at next, and is not relied on.** macOS may ask the person at the Mac whether the helper may use Apple Music. Where it has refused, or has not answered, `home` is answered `homeNotAllowed` in words that say so, and nothing is sent. But on Dec 23, 2026 a helper built by the package and started from a terminal was told by MusicKit that it had the leave, with nobody having been asked. So the switch is the helper's own.
- **A helper that Apple does not know yet answers `homeNotAllowed` too.** Apple gives Home to a program whose developer has it registered for MusicKit. Until then the helper says so in words, and not as a failure: it stands until that is mended at Apple's developer site, nothing at the Mac or at the handset changes it, and a search needs none of it. So a handset says it in plain words after its words for searching, as it says a Home that is off. The helper still asks Apple afresh, no more often than every 15 seconds, so Home comes by itself once Apple knows the helper. A helper released before Dec 23, 2026 at 8:30 PM MST answered this `homeUnavailable`, and the app showed it as a warning in the place where the listener searches.
- **What cannot be given is an error with words for the screen:** `homeUnavailable`. Music is signed in to no account, the account has no subscription, or Apple does not answer. `message` says which.
- **A handset says either after its words for searching, in plain words, and asks again at a tap.** The place Home is shown in is where the listener searches Apple Music, and a search needs no Home. So neither `homeNotAllowed` nor `homeUnavailable` stands there alone or as a warning. The app does so since Dec 23, 2026.
- **A helper that Apple refused asks Apple afresh.** MusicKit keeps what Apple last answered about the helper, also a refusal, and answered from that for as long as the helper ran: on Dec 23, 2026 a helper refused before Apple knew its identifier went on being refused until it was restarted. The helper now has MusicKit pass its kept answer over while the last answer was a refusal. So a helper that Apple comes to know gives Home at the next asking, with no restart.
- **`home` is answered within 20 seconds.** That is how long the helper waits for Apple in all, also when it asks Apple about itself first, after a refusal: the two share the one wait. A handset waits a little longer than that for the reply, so that an answer that comes at the end of it is not passed over: the app waits 23 seconds. The two figures are to change together.
- **The words are for a phone's screen.** Each `message` for `home` is a sentence or two of 135 letters at most, which is three lines under the app's search field, and none has a command in it: a phone breaks a command at its hyphens. What is done at the Mac is said by the helper's own commands there.
- **It needs no Music.** Apple answers the helper, and Music is not asked. A play sequence under way and a Music that is slow to answer do not keep it waiting.
- **It is a list, and changes nothing Music does.** A handset asks for it when the place for it comes in front. How long a handset keeps it is the handset's own.
- **The helper keeps what Apple gave for ten minutes,** and answers every handset from it. After Apple gave none it is not asked again for 15 seconds, and the same answer is given. Home turned off at the Mac, or macOS's leave taken away, ends what was kept. Which stations are kept at the Mac is read afresh each time.
- **A helper built before Dec 23, 2026 answers `badRequest`, "The helper does not know the request …",** as for every request it does not know. `hello` does not say what a helper can do.
- **Pictures are not in it.** MusicKit gives each item the address of a picture on Apple's image host, which the helper contacts for the cover of the playing track and for nothing else.
- **What goes to Apple** is the request for the listener's recommendations, with what MusicKit adds to say which developer's program asks and for which listener. Nothing of the library goes with it, nothing of what is played or searched for, and nothing is written to the account. The helper sees neither token and keeps nothing of the account. Its log has how many sections and items came, and none of their words.

**What has been run.** The helper's tests, against a stand-in for Apple Music: Home given and kept, the refusals, Home turned on and off at the Mac, macOS's question answered either way, and a handset refused `homeLeave`. On the development Mac the built helper was also started for that Mac alone, in a home folder of its own, with Home off as it begins: its `home` command said so, a `home` request was answered `homeNotAllowed`, and MusicKit said the helper had macOS's leave. On the Hi-Fi Mac on Dec 23, with the helper as its developer released it: Home was turned on, macOS put its question on the screen and was answered there, and Apple was asked. Apple's token service does not know the helper yet, which the helper says as `homeNotAllowed` in plain words, and it has asked afresh at each asking since, with no restart. The phone shows those words after its words for searching. The stations kept at the Mac were run on Dec 25 by the helper's tests alone: with Apple giving a Home, refusing it and not answering, with Home turned off, and one of them played. Taken here without having been seen: that Apple makes the helper's token for a program signed with a Developer ID outside the App Store, that Apple Music's identifier for an album of the catalog is the number the search service gives, and how much of a real Home is albums.

### A station

A station of Apple Music's is chosen with `play`, by the reference its line of Home has.

```json
{"type": "play", "id": 45, "item": {"source": "station", "stationId": "ra.978194965"}}
{"id": 45, "ok": true}
{"type": "play", "request": 45, "stage": "starting"}
{"type": "play", "request": 45, "stage": "playing"}
```

- **The helper hands Music the station's link, and neither a stop nor a play after it.** Music starts a station by its link alone. The stop and the play that an album takes end what was on and start nothing. [The plan](PLAN.md#a-station-to-begin-with-and-the-pictures-that-stop-music) has both trials.
- **The stages are `starting`, and then `playing` or `failed`.** There is no `opening`, since nothing is looked up. `playing` comes when the sound of another track than before has begun, or of the same one from nearer its start.
- **The station that is on already goes on.** Music starts nothing anew for its link, and its scripting does not say which station is on. So the helper waits 15 seconds for a change, leaves Music with what it plays, and ends the sequence as `failed` with the reason `musicWentOn`, "Music goes on with what it was playing. It does that when the station chosen is on already." Nothing need be wrong then, and a handset says it plainly and not as a fault. Helper 0.3.5, the first with stations, gives the reason `playFailed` here, with the same words. While it waits, the helper tells the remotes every second what Music plays. Up to helper 0.4.1 they were told nothing until the wait was over.
- **Tapped again as it begins, a station is the same choice.** Whoever hears nothing yet taps once more. That is so where Music was handed this station's link less than 15 seconds ago, a remote has chosen nothing else since, and Music has gone on to the station, heard or not. Music is sent nothing then, and `playing` comes as soon as the station is heard. The first tap's sequence ends as `replaced`, if it was still under way. What somebody begins at the Mac itself in those seconds is taken for the station. Up to helper 0.4.1 the second tap was a choice like the first: the helper waited 15 seconds for yet another track, and ended it with `musicWentOn`.
- **A Music that stands silent five seconds after the link is handed it once more,** and is stopped before that where it stood paused on a track. No play is sent, so nothing but the station can begin.
- **Music's shuffle is left as it is,** since a station has no order to keep. A repeat of one track is ended, as for every choice.
- **An alert of Music's ends the sequence,** as any sequence. Whether Music puts one up, to ask about tracks that were put next, before it lets a station begin is not known.
- **`playNext`, `playShuffled` and `album` refuse a station** with `badRequest`: it is no one track, and it has neither an order nor a list.
- **The reference is handed back unchanged and written to no log.** The identifier of a listener's own station stands for that listener, and so does its name. Neither is in the helper's log.
- **A helper built before Dec 25, 2026 gives a station no `item`,** and answers `badRequest` to a `play` that names one.

**What has been run.** On the Hi-Fi Mac on Dec 25, 2026, once, by a script that sent Music what the helper sends: the link of a real station, with a playlist of the library playing. Music was playing another track 0.9 seconds after, the first sound came after 1.5 by the system's audio log, the track after it was known, and no alert came. The helper's own code for it has met the tests' stand-in alone. **The second tap was seen on Dec 30, 2026,** at the Hi-Fi Mac with helper 0.4.1: the Mac had just been started, a station took 9.2 seconds to be heard, and a phone chose it once more as it began. For 15 seconds no remote was told what played. What the helper does since then has met the stand-in alone. Not tried: a station chosen while Music is paused, stopped or closed, the one Music is paused on, a station with tracks waiting that were put next, and a station out of a real Home.

### A track that Music does not play

While a station's track plays, Music asks Apple for the next one, and now and then Apple refuses it. Music then plays the track it has to its end, goes to the next one all the same, and pauses there at 0:00. A play does not help: Music stops, and lets go of the track. The Hi-Fi Mac's records have this three times in the month before Dec 27, 2026, each time until somebody came, after 43 seconds, four minutes and twenty-one.

```json
"standstill": {"text": "Music came to this track and does not play it. Play goes on to the next one.", "over": false}
```

- **The state has `standstill` for as long as Music stands there.** It comes in the same state as the pause. A remote shows `text` as it is, where it shows a notice. Once Music has stopped with no track the words are "Music did not play its next track, and has stopped. Choose something to play." No word in `notices` goes with it, since an app from before that day would say that it does not know the word.
- **`play`, `playpause` and `next` go past the track then.** Music is told to go to the next one, once more after three seconds where it stays, and to play where it stands still there too. The request is answered at once, and the state says the rest. `standstill` goes with the tap, and comes back where Music does not play, which can take 16 seconds. A second tap in that time goes past no further track once Music has got to the next one: it is the plain command then. Any other choice takes `standstill` away as well.
- **After an error of Music's own the helper has Music go on by itself.** The reason is in Music's log, and RateCue reads it: its status has `pausedForErrorAt`, the time of such a pause, for as long as Music stands there. The helper reads that status once a second, with no remote connected as well. Five seconds after the pause it looks at Music. Where Music still stands at 0:00 of a track, with no alert on the screen and its volume above 0, it is told to go on as for a remote's `play`.
- **`over` is true then,** with the words "Music did not play a track. The helper went on to the next one." They come with the state that has the next track playing, and go after 20 seconds. A remote shows them without a warning.
- **It does so once for each pause,** no later than 30 seconds after it, and at most three times in ten minutes. A remote's own word stands: a `pause` up to three seconds before it, any other `transport` but `next` in the same second or after it, and a choice that was still being started then. And a helper that knows no remote leaves Music alone.
- **Without RateCue's word the helper starts nothing.** That is so where RateCue does not run, with a RateCue up to 0.11.2, and for every pause that somebody asked for.
- **The words about where Music stands go by that alone,** because Music's scripting gives no reason. The track before was heard in the last four seconds and had come to its end. Music is paused at exactly 0:00 of another one, and has been for two seconds. And no remote has sent a `transport` since the track before was heard. Somebody who pauses at the Mac just as a track begins looks the same.
- **Not seen:** whether a skip gets Music on there.

### The check for updates

The helper says whether a newer helper is released, and which app is the newest. It tells and installs nothing. The owner asked for it on Dec 24, 2026.

```json
{"type": "updates", "id": 43}
{"id": 43, "ok": true, "updates": {
  "lookedAt": "2026-12-25T18:00:05.120Z",
  "helper": {"version": "0.3.3", "build": 210, "commit": "34e1f07", "newer": true,
             "newest": {"version": "0.3.4", "build": 220, "commit": "bbbbbbb", "published": "2026-12-25T17:00:05.000Z"}},
  "app": {"newest": {"version": "0.2.0", "build": 12, "commit": "1234abc", "published": "2026-12-25T17:00:05.000Z"}}
}}
```

- **`helper` is the helper that answers,** by `version`, and by `build` and `commit` when its build says them. `newest` is the newest released helper, with the day it was `published`. `newer` is true when that one has a later version than the helper that answers, and false otherwise: the helper does the comparing for itself.
- **`app` has the newest released app for Android in `newest`,** and no `newest` while none is released. The helper does not know which app a handset runs, so that app holds its own version and commit against it. An app for Apple's devices is told nothing of itself here, and passes `app` over.
- **`lookedAt` is when the releases were last looked at.** What was found then answers every handset for a day. With `fresh` true the helper looks now, but not within five minutes of the last look. Nothing is looked at by a clock: with no request there is no look.
- **A released helper is a release of this project's repository whose tag is `helper-<version>-<commit>`,** as `helper-0.3.3-34e1f07`, and its title has the build's number. A released app is one whose tag is `app-<version>-<commit>`, and that is the app for Android. No release of another app has a tag that begins with `app-`: the helper would take it for Android's, and tell every phone of it. The newest is the one with the highest version. A draft is no release, and a tag of any other form is passed over.
- **The helper asks GitHub for the list,** where the repository is public. The request carries no account, no token, no cookie and no identifier. It names the program, and not its version, the languages the Mac is set to or its system. GitHub sees the address it comes from. An address with no login is given sixty answers an hour, which is why what was found is kept.
- **What a handset is told holds versions, build numbers, commits and days.** Nothing else of the list is passed on, nothing in it is fetched or followed, and nothing is installed.
- **Turned off at the Mac,** the answer is `updatesOff`, "The check for updates is turned off at the Mac.", and GitHub is asked nothing. It is on until it is turned off there, with `ratecue-remote-helper updates --off`. No handset can turn it.
- **When the releases could not be looked at,** the answer is `updatesUnavailable`, with words that say why: the place did not answer, it was asked too often from this network, with `retryAfter` in seconds, or what came was no list. It is then not asked again for a minute, or for as long as it said.
- **A handset says it in Settings and nowhere else.** A release that is out is no fault, and nothing on Now Playing or in the lists reads as one.
- **A helper built before that day answers `badRequest`,** as to every request it does not know.

**What has been run.** The helper's tests, against a stand-in for the place: the answer, one look for every handset in a day, a request to look now, the switch at the Mac, a place that does not answer and one asked too often. One of them reads GitHub's own answer for this repository, kept as it came on Dec 24, 2026. A build of the helper at the development Mac asked GitHub that afternoon, through `remotectl updates` and through the helper's own command: it said that helper 0.3.3, build 210, is released and is newer than that build, and that no app is released. Turned off there, it answered `updatesOff` and asked nothing. Not seen: a released app, since there is none. GitHub's answer when it is asked too often. And anything from a handset.

## 6. Events

**`state`** is the whole state, sent whenever anything in it changes and no more than four times a second. The position is not streamed: the handset works it out from `position`, `positionAt` and `player`. It is told anew where Music was moved along or stood still. Where a handset would be more than 1.5 seconds out, that is at once. Where it would be more than 0.1 out, it is as soon as two looks at Music, one after the other, agree on it, which takes a second or two. A helper up to 0.4.0 says nothing of a place that is 0.3 seconds out or less, and one up to 0.3.18 of one that is 1.5 seconds out or less. Up to 0.4.0 `positionAt` is late besides, by 0.13 seconds where it was measured, so a handset has the track that far behind.

The values below are made up to show the shape.

```json
{
  "type": "state",
  "at": "2026-12-21T16:22:05.120Z",
  "music": {"running": true, "allowed": true, "player": "playing", "volume": 100, "soundCheckLevel": 58, "shuffle": false, "repeat": "off"},
  "master": {"loudness": -11.25, "loudestPassage": -8.5, "truePeak": 0.25},
  "track": {
    "title": "…", "artist": "…", "album": "…",
    "duration": 324.0, "position": 1.5, "positionAt": "2026-12-21T16:22:05.100Z",
    "from": "catalog", "artwork": "…", "favorite": false
  },
  "format": {
    "available": true,
    "text": "96 kHz / 24-bit", "rateHz": 96000, "bitDepth": 24,
    "lossy": false, "dolbyAtmos": false,
    "level": "decoderConfirmed", "confirmed": true, "certainty": "Confirmed by Music's decoder"
  },
  "next": {"rateHz": 44100, "bitDepth": 16, "stage": "prebuffered"},
  "device": {"rateHz": 96000, "bitDepth": 24, "switching": true, "match": "matches", "matchText": "Device matches the track format"},
  "notices": []
}
```

- `at` is the helper's time as the state is sent, and `positionAt` is when the position was read, both by the Mac's clock. A handset takes `at` for the helper's time at the moment the state arrives, and never holds a stamp against its own time of day, which may be wrong. The answers to `hello` and to `state` can have the state of the last change in them, which is minutes old when another handset has been connected for as long. Its `at` is the time of the answer all the same. A helper up to 0.3.10 left the time of the last change there, so a handset that joined another had the track where it was then, until something changed.
- `music.allowed` is false when macOS has refused the helper control of Music.
- `music.canOpen` is true while Music is not open and the helper opens it when asked. It is absent otherwise. [Opening Music](#opening-music) has the rest.
- `music.soundCheckLevel` is the level that Music gives the track by itself, in whole percent: 58 where it multiplies every sample by 0.58, 129 where it turns a quiet track up, and 100 where it leaves the samples alone. Music calls this Sound Check, and `music.volume` does not show it. The number is RateCue's `soundCheckLevel`, which RateCue reads in Music's log. It is absent when there is no track, and when RateCue gives none: a RateCue up to 0.10.2 never gives it, one up to 0.11.3 gives none while Music is paused, and a helper up to 0.3.13 does not pass it on. It is absent for the first three seconds of a station's track as well, in a helper from 0.4.3 on, since RateCue can still give the level of the track before then, and Music can turn a track down some way in. **It is no notice,** because Music does this to nearly every track of a station, with Sound Check off in its settings too. The level can change inside a track: when a track is put next while a station plays, the one that is playing goes to 100 in the same second.
- `music.station` is true while a station plays, as far as the helper knows, and absent otherwise. Music's scripting does not say it. So it is so from the choice of a station by a remote, until a remote chooses something else or Music is closed. A station that somebody began at the Mac is not told of. One that somebody left at the Mac for something else is told of still, unless Music's shuffle is on, which it never is while a station plays. A helper up to 0.4.1 does not tell of a station that began only after another command had cut its choice short, nor of one that was on when such a command cut short the choice of something else. A remote goes by it only where there is no `soundCheckLevel`: [what a remote asks first](#what-a-remote-asks-first). It does not say which station it is.
- `master` is how loud the track is as it left its mastering, before Music's own level. It stands beside `music` because Music does nothing here: `soundCheckLevel` is not in these numbers, and no level of Music's changes them. `loudness` is that of the whole track, in LUFS, and is always there. `loudestPassage` is that of its loudest three seconds, in LUFS. `truePeak` is its highest peak, between the samples too, in decibels against full scale, and above 0 it is over full scale. That peak need not lie in the loudest three seconds. They are RateCue's `masterLoudness`, `masterLoudestPassage` and `masterTruePeak`, which RateCue reads in Music's log, and they are passed on as they come, not rounded: a loudness in steps of a quarter, a peak in steps of 1/32. The last two are absent where RateCue has none. `master` is absent when there is no track, and when RateCue gives no loudness: a RateCue up to 0.11.3 never gives it, and a helper up to 0.3.17 does not pass it on. **It is no notice either.** The helper calls no track loud: from which numbers on a remote does, and in what words, is in [`Protocol/rules`](Protocol/rules).
- `music.shuffle` is Music's shuffle, on or off. It is absent when Music was not read. [Shuffle](#shuffle) has the rest.
- `music.repeat` is Music's repeat: `off`, `one` or `all`. It is absent when Music was not read. [Shuffle](#shuffle) has the rest.
- `track` is absent when Music has no current track.
- `track.favorite` is whether the track is a favourite of the listener's, as Music says. It is absent when Music does not say. [The star](#the-star) has the rest.
- `format` comes from RateCue's status and from nowhere else. `level` and `certainty` are RateCue's own `certaintyLevel` and `certainty`. `confirmed` is true for the levels `verified` and `decoderConfirmed`. When RateCue is not running or its status is stale, `available` is false and the other fields are absent.
- `next` and `device` are RateCue's `upcoming`, `deviceRateHz`, `deviceBitDepth` and `switchesDevice`, absent when RateCue gives none. `next` is given only while Music plays, as RateCue's own menu gives it. For a Dolby Atmos item it has `dolbyAtmos` true and no rate.
- `device.match` is whether the device has the track's own format, by RateCue's word: `matches`, `differs`, or `onPurpose` where RateCue holds the device in another format with a reason. `device.matchText` is the sentence of RateCue's **Status** line for it. They are RateCue's `deviceMatch` and `deviceMatchText`. They are absent where RateCue does not say, as with nothing playing, with an estimate, or when Music plays to another device, with every RateCue up to 0.11.0, and with a helper up to 0.3.14. A remote shows the sentence as it stands, takes a word it does not know for no answer, and does not work the match out from the two formats: they can differ with nothing wrong. At a change of track `differs` can stand for a moment, while the device follows.
- `standstill` is there while Music stands at a track that it came to by itself and does not play, and for some seconds after the helper had it go on. [A track that Music does not play](#a-track-that-music-does-not-play) has the rest.
- The helper sends the state when it changes, and looks at Music once more 0.4 s after each command, because Music goes on reporting its old state for a moment.
- **A pause between two tracks is sent only when it lasts,** since Dec 26, 2026. RateCue can pause Music there while the device changes its format, for about a second at most: that is its option **Pause Music While the Device Switches**. So when Music is found paused in the last second of the track that played, or on another track than that one, the helper looks again every 0.4 s and sends the pause once it has stood for two seconds. A `hello` in that time is answered with the state before. Any other pause is sent at once, and so is one that a remote asked for. With a helper up to 0.3.14 a track that plays can look paused at 0:00 for five seconds.
- `musicNotResponding` is given once Music has been "paused" with nothing loaded for three seconds. Music passes through that state for a moment as it quits.
- `musicNotAnswering` is given when Music left the helper's last look unanswered, in whole or in part, within its ten seconds. The state then has no track, `music.player` is `stopped`, and `music.volume`, `music.shuffle` and `music.repeat` are absent: nothing of Music was read. The first look Music answers takes the notice away and brings them back, so a handset that marks each change sees them set anew then, with nothing having changed at the Mac.
- `musicShowsAlert` is given while Music shows an alert of its own on the Mac's screen. Music plays nothing while one stands, keeps what it is sent, and acts on all of it when the alert is closed: on Dec 24, 2026, on the Hi-Fi Mac, that was 13 plays and 2 stops, nearly two hours late. So while the notice is given, `play`, `playShuffled`, `playNext`, `shuffle`, `repeat`, `favorite`, `addToPlaylist` and every `transport` are answered `playFailed`, "Music is showing a message on the Mac's screen, and plays nothing until it is answered there. Nothing was sent to Music." A sequence under way when the alert comes ends with a `failed` event in the same words, but for "Nothing more was sent to Music." The helper reads it from the system's list of windows and asks Music nothing. It does not say what the alert says. A handset passes over a notice it does not know, and a helper built before that day gives this one never.
- `notices` lists what the handset should say in words: `ratecueNotRunning`, `musicVolumeBelowFull`, `musicVolumeZero`, `musicNotResponding`, `musicNotAnswering`, `musicShowsAlert`, `otherRateSwitcher`, `logHelperNotRunning`.

**`play`** follows a `play` request, once for each stage:

```json
{"type": "play", "request": 7, "stage": "skipping", "track": 2, "of": 3}
```

`stage` is `opening`, `starting`, `skipping`, `playing` or `failed`. [A station](#a-station) has no `opening`, and nor has a choice from the library. `skipping` comes once for each skip, with the place on the album that the skip goes to, and `of` the chosen track's. Since Dec 26, 2026 most tracks of an album come without it: the helper goes straight to a track with two or more before it, in one step whose length does not depend on how many. It still skips to an album's second track, and to any where Music does not go straight to it or does not know the helper as one of its remotes. Where Music went to another track than the chosen one, the album is begun once more, and `opening` and `starting` come a second time. `playing` is sent when the track's position has moved while Music says it is playing, not when Music first says so. A Music that stands paused or stopped on the chosen track is sent play, and again every 1.5 seconds while it stands there, until the 10 seconds for the sound are up: on Dec 23, 2026 the Hi-Fi Mac's Music was left paused at the start of a ninth track, twice of two, after eight skips and with no pause sent. `playing` and `failed` end the sequence. `failed` carries a `reason` from section 7, and `playingInstead` with the title and album when something else is left playing.

**`bye`** is sent before the helper closes a connection on purpose, with a `reason`: `stopping`, `removed` when the handset's token was taken away, or `protocol`.

## 7. Errors

A reply with `ok` false has an `error` from this list and a `message` in plain words for the screen.

| `error` | Means |
| --- | --- |
| `unauthorized` | No token, or one the helper does not know. The connection is closed. Where the helper cannot say whether it knows the token it is `handsetsUnavailable`. |
| `unsupportedProtocol` | The helper does not speak the version asked for. `protocols` lists the ones it does. |
| `badRequest` | A field is missing or has a value the helper does not accept. |
| `musicNotRunning` | Music is not open. The helper opens it for `openMusic` and for no other request. |
| `musicRefused` | macOS has not let the helper control Music. Or, for `playNext`, has not let it use Music's window. `message` says which. |
| `musicTimeout` | Music did not answer within 10 seconds, and may still act on what it was sent. Or nothing was sent: Music was not answering already, or a command had waited five seconds for its turn. `message` says which. |
| `musicVolumeZero` | Music's own volume is at 0, where Music does not start playing. |
| `musicNotResponding` | Music is "paused" with nothing loaded and does not act on play. `message` says what brought it back in the trials. |
| `tooManyHandsets` | The helper has 16 handsets paired already. One has to be removed at the Mac. |
| `handsetsUnavailable` | For `hello`, `pair`, and what is done with the handsets at the Mac: the helper could not read its list of them, or not write it, on a full disk for one. Nothing was changed, and the handset keeps the pairing it has. `message` says which. With every helper after 0.3.18. |
| `searchUnavailable` | Apple's search service did not answer. Or, for what is to be played or put next, it did not within the five seconds that a tap has, and nothing was sent to Music. `message` says which. |
| `searchLimited` | Too many searches in a short time. `retryAfter` gives seconds. |
| `notStreamable` | The result cannot be played from Apple Music. |
| `wrongTrack` | Music is playing something other than what was chosen. Or, for `favorite` and `addToPlaylist`, something other than the track the request named, or nothing, and nothing was marked or added. For a `seek` it is another track than the one that the state last named, and nothing was moved. For `lyrics` it is the same: Music is not on that track, or went on while its words were looked up. |
| `notAdded` | For `addToPlaylist`: Music has not added the track. The playlist has it already, Music no longer has the playlist, Music fills the playlist by a rule of its own, Music would not add it, or the track was asked into the library and was not there in time. Or Music did not say what the helper has to know first. `message` says which. |
| `notConfirmed` | For `addToPlaylist`: Music was told to add the track, and whether the playlist has it could not be seen: the playlist does not show it, Music did not answer in time, or Music gave an error and then did not say what the playlist has. A handset reads the playlist again. `message` says which. With every helper after 0.3.18. |
| `playFailed` | The play sequence ended without Music playing, or reached the longest time it is allowed: 30 seconds and 2 more for each skip. Or there was nothing to play, and Music was sent nothing: a playlist with no tracks, a track or a playlist Music no longer has, or a track Music has no file for. Or Music is showing an alert of its own on the Mac's screen, and nothing that plays is sent into one: that is also the answer to a `transport`, a `shuffle`, a `repeat`, a `favorite` and an `addToPlaylist` then. Or, for `playNext`, the track was not put next. Or, for `shuffle` and `repeat`, Music let the setting go by. `message` says why. |
| `musicWentOn` | For a station: Music was handed its link and goes on with what it was playing, as it does when that station is on already. It comes as the `reason` of a `failed` stage. It is no fault of anybody's, and a handset says it in plain words. Helper 0.3.5 says `playFailed` here. |
| `replaced` | A newer `play` request took this one's place, or a `transport` request came before it played. |
| `volumeLocked` | A volume other than 100 was asked for while the slider is off. |
| `homeNotAllowed` | For `home`: Home is not turned on at the Mac, or macOS has not let the helper use Apple Music, and nothing was sent to Apple. Or Apple does not know the helper yet, which nothing at the Mac changes. `message` says which. It is no fault of the handset's or of Music's, and a handset says it in plain words. With a station kept at the Mac it is not the answer: the words come as the `note` of the Home that is given. |
| `upNextUnavailable` | For `upNext`: Music did not say what it plays next, or the helper was started with no way to ask. Or, for `musicPairing`, the helper could not make itself known to Music. |
| `musicNotPaired` | For `upNext`: Music does not know the helper as one of its remotes, and tells its list to those alone. `musicPairing` is what mends it, or the helper's setup at the Mac. |
| `musicNotOpened` | For `openMusic`: macOS did not open Music, or the helper was started with no way to have it opened. |
| `lyricsNotAllowed` | For `lyrics`: the request does not name the service that has them in `ask`, and nothing was sent to it. |
| `lyricsUnavailable` | For `lyrics`: the service did not answer, or is left alone for a while, with `retryAfter` in seconds. Or the helper has nobody to ask. |
| `updatesOff` | For `updates`: the check for updates is turned off at the Mac, and nothing was asked of anybody. |
| `updatesUnavailable` | For `updates`: the releases could not be looked at. The place did not answer, was asked too often, with `retryAfter` in seconds, or gave no list. `message` says which. |
| `homeUnavailable` | For `home`: there is no Home to give. Music is signed in to no account, Apple Music's privacy notice has not been agreed to at the Mac, the account has no subscription, Apple did not answer, or the helper was started with no way to it. `message` says which. With a station kept at the Mac it is a `note`, as above. |

## 8. Not in version 0

- Changing the queue but by [Play Next](#play-next), which was added on Dec 22, 2026: play later, taking a track out, moving one, and clearing it. [Up Next](#up-next), which shows the queue, was added on Dec 25, 2026.
- Playing an album, an artist, a genre or a composer of the library as one, in order. [The library](#the-library) says why.
- Pictures for the library's lists.
- An album, or the library's songs, played shuffled. A playlist is what `playShuffled` takes.
- Making, renaming or deleting a playlist, taking a track out of one, and adding anything to one but the track that plays. [Add to a playlist](#add-to-a-playlist) was added on Dec 24, 2026.
- A star for anything but the track that plays: a line of a list, an album, an artist or a playlist. Ratings, and Suggest Less. [The star](#the-star) was added on Dec 24, 2026.
- Installing a release, from a handset or by the helper itself. [The check for updates](#the-check-for-updates), which tells, was added on Dec 24, 2026.
- Choosing an AirPlay output.
- Pictures for the library's lists, for a playlist's tracks and for the lines of Home. A search's results in the catalog, an album's tracks and an artist's albums have theirs since Dec 24, 2026.
- Playing an artist's page, and Apple Music's own playlists. An artist's albums are listed since Dec 24, 2026.
- Playing a playlist of Apple Music's that [Apple Music's Home](#apple-musics-home) names, and pictures for the items of Home. Home itself was added on Dec 23, 2026.
- Finding a station by a search, and changing from a handset which stations are kept at the Mac. [A station](#a-station) was added on Dec 25, 2026.
- Anything that changes RateCue.
