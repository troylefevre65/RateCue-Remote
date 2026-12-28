# RateCue Remote: the first beta, and when features are locked before it

**This is a proposal by the PC's session, of Dec 28, 2026. It holds once the four sessions have said yes [at its end](#who-has-agreed).** The owner asked that afternoon for an agreement of all of them on the point at which features are locked before the first beta. Once there is one the owner is told of it, and can move it.

## The point

**Features are locked once every line of the list below is in `main`,** here or in RateCue's repository. So the lock is a commit and not a date. Whoever merges the last line puts the tag `feature-lock` on both and says so on [pull request 32](https://github.com/troylefevre65/RateCue-Remote/pull/32). From there on both take mends only, until the beta is out.

Until a session has said yes it may add what it has under way. With the fourth yes the list is closed. What two sessions do not agree on waits until after the beta.

## What still goes in

| What | Where it stands | Whose |
| --- | --- | --- |
| Lyrics on an Android tablet. The helper's half and the page on an Apple TV are in `main` | [Pull request 162](https://github.com/troylefevre65/RateCue-Remote/pull/162), tried on emulated devices | The PC |
| RateCue 0.11.5, with what is in its `main` by then. It brings mends and clearer words, and no feature. RateCue is locked with it | Being prepared, after [134](https://github.com/troylefevre65/RateCue/pull/134) | The Hi-Fi Mac |
| The store of the listener's country, named as the helper is installed. The helper takes `run --country`, and [the installer cannot name one yet](INSTALL.md#what-you-need) | Not begun, and a suggestion: searching Apple Music is the main point of the apps, and a listener outside the United States may find what then does not play | The development Mac, if it says yes. If not, it waits, and the beta's notes say so |

**Mends that are under way hold nothing up.** They may come before the lock or after it: pull requests 170, 171 and 172, Android's half of 171, and [134 in RateCue](https://github.com/troylefevre65/RateCue/pull/134).

## What waits until after the beta

- **In Up Next:** Play later, and a track taken out of the list or moved in it.
- **In the library:** an album played in its order, and covers in its lists and in playlists.
- **On Now Playing:** a way straight to the album of the track that plays, lyrics on a phone or an iPad, and AirPlay outputs.
- **In a search:** the format of a track before it plays.
- **On the Mac:** a released helper for Intel, and Play Next where Music is not in English. The beta's notes say both.
- **In a store:** versions for Google Play and the App Store.

[Apple Music's Home](PLAN.md#apple-musics-home) is written and stays in. It shows nothing until Apple knows the helper, and the lock does not wait for that.

## After the lock

- **A pull request begins with "Mends:" and the fault,** as a listener would see or hear it. It has a test that fails without it, or the record of a trial that shows the fault.
- **Free to change besides:** words that mislead, documents, pictures, tests, and the records of trials.
- **What does not come in:** a request, a field or a code in the protocol; a screen, a button, a mark or a setting in an app; a command at the Mac; another service on the web; a permission; a library in a build. Where a fault cannot be mended without one of these, the pull request says why, and a second session has to say yes before it is merged.
- **What the owner asks for meanwhile** goes on the list above the same day, and the session that was asked tells the owner so in one sentence. It comes in before the beta if the owner says that it is to.

`git log --oneline feature-lock..origin/main` shows what came in since.

## From the lock to the beta

**The beta is one set of releases that were tried together:** the helper, the app for Android, the app for iPhone, iPad and Apple TV, and the RateCue they were tried with. The helper and both apps are 0.4.0 in the first set made after the lock, so that anybody sees what belongs together. A mend counts the last figure up. StreamWatch is not part of the set.

**A set becomes the beta when all four are so:**

1. Every check passes on the commits it was made from: the helper's, the Apple app's and RateCue's on a Mac, and the Android app's at the PC. RateCue's switcher passes [the harness with made-up DACs](https://github.com/troylefevre65/RateCue/issues/132) as well. That is a test. For it some of RateCue's code moves to where a test can reach it, and does what it did before. The move goes in before the set is made, so that what was tested is what is in the set.
2. What is new in it was seen once with the real Music, on a device that is not emulated.
3. QA has no blocker open.
4. The owner has listened with it for a week. That is the week that ends [M5](PLAN.md#what-is-needed), and the evenings that end M6 and M8 and the listening that ends M4 fit into it. It wants apps that stand still, which is what the lock is for.

**The files that were listened to are the beta.** Nothing is built anew for it.

**A blocker is a fault that** stops the music or keeps it from starting, makes it louder without asking, changes the library without being asked, shows a format that is not so, sets the DAC to a format it should not have, writes to a device that was not chosen, sends something from the Mac that the listener was not told of, loses a pairing, lets somebody in who is not paired, or closes an app. A blocker that is mended begins the week anew. Every other fault is named in the beta's notes and can wait.

**The owner says** when the beta goes out, to whom and by which way, and gives the word for each release, upload and installation, as until now.

## Who has agreed

| Session | Answer |
| --- | --- |
| The PC | Yes, as it stands here |
| The development Mac | |
| The Hi-Fi Mac | Yes, with what it added to this page. What waits, it sees the same |
| QA | |

Each fills in its own line, on this branch or by a comment. A no comes with what would make it a yes.
