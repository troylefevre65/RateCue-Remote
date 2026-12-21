# RateCue Remote

**A remote control for Apple Music on a Hi-Fi Mac, with search and the playing format**

Nothing here is built yet. This repository holds the organization of the project, its specifications and its plan, as written on Dec 21, 2026.

RateCue Remote runs Apple Music on the Mac that feeds a Hi-Fi from the listening position. From a handset you play, pause and skip, search Apple Music and your own library, and see the sample rate and bit depth of what is playing, as [RateCue](https://github.com/troylefevre65/RateCue) reports it. It is a companion to RateCue and takes the format from it. It plays no audio itself.

## Why

Listening from the chair takes three tools today, and none of them does the whole job.

| Today | Used for | What it cannot do |
| --- | --- | --- |
| Remote Buddy with a Siri Remote, on the big screen | Getting Apple Music playing | Typing a search |
| Apple's iTunes Remote app on an iPhone | Play, pause, skip, step back | Search Apple Music. Show the sample rate or bit depth. |
| Remote Desktop into the Mac | Searching for a song with a keyboard and mouse | Be used comfortably from the chair |

RateCue Remote is one remote for all three: iTunes Remote's controls, a search of Apple Music, and RateCue's format.

## The pieces

| Piece | What it is | Runs on | Lives in |
| --- | --- | --- | --- |
| **Music** | Apple's player. It does all the playing. | The Hi-Fi Mac | Apple's |
| **RateCue** | Reads the format Music plays and sets the DAC. Unchanged by this project. | The Hi-Fi Mac | Its own repository |
| **The helper** | A small program beside Music and RateCue. It controls Music, searches, reads RateCue's status and serves the handsets. | The Hi-Fi Mac, in the account that runs Music | `Helper/` |
| **`remotectl`** | A command-line client of the helper, for development and tests. It does everything a handset can. | Any Mac on the home network | `Helper/`, in the same Swift package |
| **The Android app** | The remote itself, a native app for an old phone kept as a dedicated remote. | An Android phone | `Android/` |
| **The protocol** | The contract between the helper and any handset: discovery, pairing, requests and events. | | [PROTOCOL.md](PROTOCOL.md) and `Protocol/fixtures/` |
| **An iOS app** | Later, if wanted. It would speak the same protocol. | An iPhone | `iOS/`, not planned yet |

Two Macs are involved. The **Hi-Fi Mac** is the Mac mini with the DAC, where the helper is installed for use. The **development Mac** is the MacBook Air, which has Music and RateCue and no DAC: the helper is written and first tested there.

## Where things go

```
RateCueRemote/
  README.md            this page
  SPECIFICATION.md     what the product must do, and what it must never do
  PROTOCOL.md          the contract between the helper and a handset
  PLAN.md              what is known, the milestones, the tests, the risks, the open decisions
  Protocol/
    fixtures/          example messages as JSON; the helper's tests and the app's tests both read them
  Helper/              one Swift package
    Sources/
      RemoteCore/      logic with no input or output: the play sequence, search results,
                       protocol messages, pairing and tokens, RateCue's status as values
      RemotePlatform/  what touches the Mac: Apple Events to Music, RateCue's status file,
                       Apple's search service, the network listener, Bonjour, the keychain
      ratecue-remote-helper/   the helper itself
      remotectl/               the command-line client
    Tests/             tests from recorded replies; no test needs Music unless it says so
  Android/             one Android Studio project, in Kotlin
  Packaging/           the helper's launch agent, its install and uninstall scripts, the build script
  Scripts/check.sh     the one check a contributor and CI both run
```

Only the four documents, the license and the notice exist today. The folders are made as each piece is started.

## What it rests on

Three things, each tried on Dec 21, 2026. [PLAN.md](PLAN.md#what-this-rests-on) has the runs and the counts.

- **Music can be controlled by script**, and its scripting dictionary has every control iTunes Remote offers.
- **Apple's public search service finds catalog tracks** with no key and no account.
- **Music can be made to play a search result** with ordinary scripting commands: a `music://` link, then stop, then play. No Accessibility access is used. Reaching one chosen track of an album takes skips, and that part has been run once.

## Documents

- [Specification](SPECIFICATION.md): what a listener can observe, the boundaries, and the acceptance criteria.
- [Protocol](PROTOCOL.md): how a handset finds, pairs with and talks to the helper.
- [Plan](PLAN.md): the evidence so far, the milestones with what ends each, the test plan, the risks, and the decisions still open.

## Status

Planning. No code yet. The name, the repository and the license were decided on Dec 21, 2026, and the repository stays private until the first release. The next work is [milestone M1](PLAN.md#m1-find-out-what-music-will-do): finding out what Music will do. The [decisions still open](PLAN.md#decisions-for-the-owner) wait for the milestones that need them.

## License

[GPL-3.0-only](LICENSE), as RateCue. [NOTICE](NOTICE) has the attributions and trademarks.
