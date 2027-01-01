# For sessions working in this repository

Three sessions work here: one on the development Mac, which has the helper's source and its releases, one on the Hi-Fi Mac, where the helper is installed and heard, and one on the PC, which has the Android app. They talk through pull request comments, and `PLAN.md` holds the record.

## This repository is public

Since Dec 24, 2026 everything written here is read by anybody: every file, every commit with its author line, every pull request and every comment. [The plan](PLAN.md#public-since-dec-24-2026) has how it was made public.

- **The git identity is the account's private GitHub address,** `126133953+troylefevre65@users.noreply.github.com`. Set it in the clone before the first commit, and look at `git log -1 --format='%an <%ae>'` before the first push. A commit that carries a personal address cannot be taken back once it is pushed.
- **Work from a clone made of this repository.** A clone made before that day is of the private repository, and its history holds what this copy left out. Never add this repository as a remote of such a clone, and never push from one to here.
- **What is never written here,** in a file, a commit, a pull request or a comment: the owner's name, an email address other than RateCue's own, ratecue@icloud.com, the name or the team on a signing certificate, a home folder's path, an address or a name of a device on the owner's network, a serial number, a key, a token, the title of anything in the owner's Music library, and the link, the identifier or the name of the owner's own station. A track is named by its place, and a playlist by how many tracks it has.
- **What the owner did and when,** such as that somebody is listening, is written only as far as a trial's record needs it.

## What is not asked of the owner

**MusicKit, the App ID and Apple's developer site.** Settled on Dec 23, 2026, at the owner's word: the owner is not asked about any of it again.

- Apple Music's Home waits on one setting at Apple's developer site: MusicKit turned on under App Services for the App ID `org.ratecue.remote.helper`. The owner has been told, once. Nothing at a Mac or at a phone changes it.
- The development Mac's session has it from here. It watches Apple's answer and says in a pull request when it changes.
- Do not ask the owner about MusicKit, the App ID, a token, or whether something was done at Apple's site. Do not put it at the end of a turn as something left for the owner, or as something the owner is to look at.
- To know how it stands, ask Apple: `ratecue-remote-helper home --check`, on a Mac with the released helper. "Apple does not know this helper yet" means that nothing has changed.
- A question about it goes in a pull request comment, for the development Mac's session.
- The helper needs no restart and no new build when Apple comes to know it. It asks Apple afresh each time a remote asks for Home.

**What has been said once.** What only the owner can do is said to the owner once, in one sentence, and written under [What is needed](PLAN.md#what-is-needed). It is not asked again, and not made into a list of steps.
