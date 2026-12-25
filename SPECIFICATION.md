# RateCue Remote: specification

**A remote control for Apple Music on a Hi-Fi Mac, with search and the playing format**

This specification says what a listener can observe and what the product must never do. It does not prescribe internal modules. The [protocol](PROTOCOL.md) defines what passes between the helper and a handset, and the [plan](PLAN.md) says how the product is built and tested and what is known so far.

These are requirements. They were written on Dec 21, 2026, before anything was built. The helper and the Android app have been built to them since, and the plan says what was run of each and what was not. Where a requirement rests on something that was tried, the plan gives the run. Where it rests on nothing yet, this page says "to be established".

## 1. Scope

RateCue Remote controls Apple Music on one Mac from a handset on the same home network. It has three jobs:

1. **Transport.** Play, pause, skip, step back and move within a track, and show what is playing.
2. **Search.** Find a song, an album or an artist in the Apple Music catalog or in the listener's own library, or look through the library by artist, album, genre, composer and playlist, and have Music play what was chosen, at once or after the track that plays.
3. **Format.** Show the sample rate and bit depth of the playing track, and of the next one when it is known, exactly as RateCue reports them.

Music does all the playing. RateCue does all the reading of formats and all the setting of the DAC. The product adds a helper on the Mac and an app on the handset, and nothing else.

Non-goals:

- **Playing audio.** The product never decodes, plays, routes or processes sound, on the Mac or on the handset. A design that plays through Apple's MusicKit is out: the sound would not come from Music, so RateCue would not see it and the DAC would not follow.
- **Changing the library, but for two things.** No track, playlist, rating or setting in the listener's library is added, removed or edited. The first thing is the star: the listener can mark the track that plays as a favourite, and take the mark off, as the star in Music does. The owner asked for it on Dec 24, 2026, knowing that it is the first thing the product changes there. The second is that the listener can add the track that plays to one of their own playlists, which the owner asked for the same day. No playlist is made, renamed or deleted, and no track is taken out of one. Ratings stay out.
- **Setting the device.** Sample rate, bit depth and output device are RateCue's. The product does not write to any audio device.
- **Changing RateCue.** The product reads RateCue's status. It does not change RateCue's settings or send it commands.
- **Operating Music's window, but for one thing.** Play Next is Music's own and its scripting has no command for it, so the helper chooses it from Music's menu for a track that Music shows. Nothing else in Music's window is pressed, and nothing is typed there.
- **Use from outside the home network.** No cloud service, no account, no relay.
- **Other players and services.** Apple Music in the Music app only.
- **Playing an album, an artist or a genre of the library as one.** The library is listed by artist, album, genre, composer and playlist, as iTunes Remote lists it, and a track or a playlist is played from the lists. Music's scripting plays a track or a playlist and nothing between the two. A playlist made for the purpose would change the library.
- **Bit-perfect claims.** A matched format is not proof that the samples are unprocessed. The product repeats RateCue's wording and adds none of its own.

## 2. The helper

The helper is one program on the Hi-Fi Mac. It runs in the session of the account that runs Music, starts at login, and has no window.

- **It needs one permission, and a second for Play Next.** Automation, to control Music: macOS asks for it once. The access that macOS calls Accessibility, for Music's window: the person at the Mac gives it in System Settings. Without the second the helper does everything else, and says why a track was not put next. It asks for no log access, and no administrator rights to run.
- **It never starts Music.** A remote that asks for something while Music is not open is told so, and Music stays closed.
- **It keeps going with nobody at the Mac.** One helper runs for an account, and a second is refused. When Music quits, is opened again, or is slow to answer, the helper says which and goes on. When the Mac wakes, the remotes that were connected are kept if they are still there. If its listener fails, the helper ends and is started again by what started it. Its log is kept under two megabytes.
- **It talks to Music through Music's scripting interface, with one exception.** Every command it sends is one in Music's scripting dictionary. Play Next is not in the dictionary. For it the helper has Music show the track, through the scripting, and chooses Play Next from the menu of the track's row, through Accessibility. Music comes to the front while that menu is open.
- **It marks the track that plays as a favourite when a handset asks, and changes nothing else in the library.** It does so through Music's scripting, for the track the handset saw and for no other: a tap that arrives after Music has gone on to another track marks nothing. The handset is told whether the track that plays is a favourite. On Dec 24, 2026 Music took the mark for a track of the library, off and on again, at the development Mac, and the library's counts were as before. To be established: the same for a track of the catalog that is not in the library, and whether Music then adds the track.
- **It adds the track that plays to one of the listener's playlists when a handset asks.** It does so through Music's scripting, for the track the handset saw and for no other, and to a playlist the listener fills by hand: one Music fills by a rule takes no track. A track the playlist has already is not added again. The handset is told which playlists take a track. A track of Apple Music that is not in the library is put in the library first, because Music's scripting adds no other track to a playlist, and the handset is told that it was: Music does the same at the Mac, unless a setting of its own is turned off. Established on Dec 24, 2026 at the development Mac, for a track of the library and for one that was not in it.
- **It reads RateCue's status and nothing else of RateCue's.** It trusts a status only as RateCue's own command does: written by a running RateCue, and no more than five seconds old.
- **A program at the Mac can show it and manage it.** Its own commands answer as JSON when asked to: whether it runs, its handsets, a pairing as it opens and ends, and a handset removed. RateCue's menu uses them to show the helper, to pair a handset from a QR code in a window and to remove one, and starts and stops the helper as macOS starts it. The helper stays a program of its own, with its own permission. RateCue runs none of it, and the helper still sends RateCue nothing. The commands work for the account that runs the helper and for nobody else, and print no key.
- **It gives a paired handset the listener's Apple Music Home,** once that has been turned on at the Mac: what Apple Music has picked for the account Music is signed in to, in Apple Music's sections and words. The helper asks Apple for it, and the handset asks the helper. An album of it is opened and played as a found album is, and a station of it is played. What the helper does not play, it does not offer.
- **It gives a paired handset the stations kept at the Mac,** first on that page. The owner asked on Dec 25, 2026 for a place on the handset to begin a listening session from, away from the Mac, and begins most of them with a station. The person at the Mac keeps a station there by the link Apple Music gives for it, and a tap on the handset plays it. The helper asks Apple nothing for that, so the stations are there with Home turned off, and when Apple gives no Home.
- **It keeps its questions to Music few.** Music's scripting interface answers slowly under load, and RateCue depends on it. The helper asks Music for the playing track at most once a second while Music plays and at most once every five seconds while it does not, and as often as a play sequence needs while one runs. In a 90-second test on the development Mac, a question a second left RateCue's log as it was without. A whole listening session on the Hi-Fi Mac is [still to be tried](PLAN.md#test-cases).
- **It uses the network for five things.** It listens for paired handsets on the home network. It sends search text to Apple's public search service, with no identifier and no account. To the same service, since the owner's word of Dec 24, 2026, go the title, artist and album of a playing track of Apple Music's catalog whose cover the helper does not know, to find that cover. Once the person at the Mac has turned that on, it asks Apple Music for the listener's Home, in the name of the account Music is signed in to. And it fetches covers from Apple's image host, with no identifier and no account: that of a playing track of Apple Music's catalog, and those of the catalog's songs and albums in a list a handset shows. And it asks GitHub, where the project's releases are published, for the list of them, with no identifier and no account, to say whether a newer helper or app is released: when a handset or the person at the Mac asks, no more than once a day unless told to look now, and not at all once it is turned off at the Mac. It makes no other connection. No library content goes anywhere. Until Dec 23, 2026 this page had two uses, and no account sent anywhere: the third is the owner's decision of that day, and [Security and privacy boundaries](#7-security-and-privacy-boundaries) has what goes with it. The fourth is the owner's decision of Dec 24, 2026, made when Music was found to give the cover of another track for a track that was put next. The picture of a track of the library or of a playlist comes from Music, as before. Pictures for the catalog's lines in a search's results come from the same host since the owner's yes of that afternoon. The fifth is the owner's yes of the same afternoon to a check for updates.
- **It does nothing while no handset is connected**, other than listen.
- **It says what it cannot do.** When Music is not running, when macOS has refused it control of Music, when RateCue is not running, when Apple's search service does not answer, when Apple Music's Home is not turned on at the Mac or Apple gives none, the handset says which, in words.

## 3. The handset app

The app is a native Android app for a phone kept as a dedicated remote. It needs no Google account and no Google services, and it is installed from a file. The oldest Android version it must run on is [decided with the phone](PLAN.md#decisions-for-the-owner).

It has four screens.

| Screen | Shows | Does |
| --- | --- | --- |
| **Now Playing** | Artwork, title, artist, album, position, the format and its certainty, the next track's format, the device's format, and whether the track is a favourite | Play or pause, skip, step back, move within the track. Mark the track as a favourite, or take the mark off. Add the track to a playlist |
| **Library** | Three lists: Apple Music, the library on the Mac, and the listener's playlists. A search field for the first two. With nothing searched for, the stations kept at the Mac and Apple Music's Home, and the library by artist, album, song, genre and composer | Open an album, a playlist or a part of the library. Play a song or a station. Put a song after the track that plays. |
| **What was opened** | An album's tracks in order, a playlist's tracks, or the next list of the library | Play an album of Apple Music from the top, or from a chosen track. Play a playlist from its top, in its order or shuffled, or one of its tracks. Play a song of the library. Put a song after the track that plays. |
| **Settings** | The helper it is paired with, its version and the commit it was built from, the state of each piece, and whether a newer helper or a newer app is released | Pair, forget the helper, keep the screen on, choose the look, have the helper look for releases now |

- **It finds the helper by itself.** No address is typed.
- **A tap on the artwork changes what Now Playing offers.** The owner asked on Dec 24, 2026 that the star take no room from the controls: a tap on the artwork takes the controls away and shows the accessory functions in their place, the star among them. The owner asked the same day for Add to playlist there as well. To be established with the app: which other functions go there, and what brings the controls back.
- **It always says what state it is in:** looking for the helper, connected, the helper cannot be reached, Music is not running, RateCue is not running.
- **It works as a remote without RateCue.** Transport and search do not need RateCue. Only the format does, and its place then says that RateCue is not running.
- **It is usable in a dark room at arm's length:** a dark look by default, large controls, and nothing that needs a precise tap.
- **It is usable by someone who cannot see it.** Every control has a spoken label, and the format is spoken with its certainty, as RateCue speaks it.

## 4. Playing a search result

Music offers no command that plays a catalog track by its identifier. The product plays a result with the sequence the [trials of Dec 21, 2026](PLAN.md#what-this-rests-on) established, and with these rules.

- **An album plays from its first track.** The helper hands Music a link to the album, stops Music and tells it to play. Until Music has loaded the album's page, play does nothing, so the helper sends it again until Music starts or the time allowed is up.
- **A chosen track is reached by skipping,** one skip at a time. After each skip the helper waits until Music's current track has changed before sending the next, and it never sends skips in a burst.
- **What plays is checked.** The helper compares the title and album Music reports with the ones chosen. If they differ, it does not go on guessing: it leaves Music where it is and the handset says what is playing and that it is not what was chosen.
- **A track in the library is played directly,** with no link and no skips, when the listener chose it from the library. It plays by itself: Music then has that one track lined up and nothing after it, going by its own log on the Hi-Fi Mac on Dec 23, 2026. What is heard when it ends was not listened for.
- **A playlist is played from its top, and goes on in its own order,** past the tracks Music does not play. Chosen at its first track it is played the same way, and goes on.
- **A track further down a playlist plays by itself,** and Music stops after it. Music's command for a track of a playlist plays that one track: on the Hi-Fi Mac on Dec 23, 2026 a playlist chosen at one of its tracks played the track and stopped, where this page had it going on from there. The helper holds a way to have the playlist go on from such a track, which is off until it has been tried against Music. [The protocol](PROTOCOL.md#what-plays-from-these-lists) has each case.
- **A list says which tracks Music passes over.** Music does not play a track whose tick is off in the library, or one it holds as a file and has no file for, when it plays the list the track is in. The helper marks both, so that a handset can show a track a list goes past. A track with no file is not sent to Music, to play or to put next: the handset is told so in words, and what was playing goes on.
- **A playlist can be played shuffled,** in an order of Music's making, from a track Music picks. The helper turns Music's shuffle on for it, through Music's scripting, and holds no order of its own. Every other choice plays in its order: when Music's shuffle is on, the helper turns it off first. That also undoes a shuffle turned on at the Mac. The handset is told how Music's shuffle stands. On Dec 24, 2026 the owner chose a playlist of 129 tracks shuffled from the phone, and by Music's own log it went on to another track by itself when the first ended. Whether each track then plays once is to be established.
- **A choice ends a repeat of one track.** Music's repeat is a setting too, and at One a track that ends begins again, whatever was chosen: the owner heard a shuffled playlist play one track without end. So before it plays a choice the helper turns a repeat of one off. A repeat of everything is left as the listener has it, and so is no repeat. The handset is told how Music's repeat stands.
- **Music is not stopped for a choice with nothing to play.** Before the helper stops Music for a track of the library or for a playlist, it asks Music whether it still has it, and how many tracks a playlist holds. A playlist with no tracks, and a track or a playlist that has left the library, is refused, and what was playing goes on.
- **One at a time.** A new choice replaces one still under way. A sequence ends within a fixed time, played or failed, and never loops: 30 seconds and 2 more for each skip, whatever Music does. No single command waits more than 10 seconds for Music.
- **The handset says what is happening** while it happens: opening the album, starting, skipping to track 3 of 7, playing.
- **Nothing is added to the library by playing.** The helper never hands Music an `https://` link, because Music takes one for an audio stream and adds it to the library.
- **A track can be put after the one that plays,** which is Music's Play Next. What plays is not touched, and what Music had lined up goes on after the track. It needs a track playing, or paused, to be put after. The helper does it in Music's window, which then shows the track, and [the protocol](PROTOCOL.md#play-next) has how. Music comes to the front for a second or two while it is done, so the helper waits for the keyboard at the Mac to have been quiet for a second first, and tells the handset to ask again when somebody keeps typing. Done once by hand on the Hi-Fi Mac, the track played next and Music's list went on after it. Done from the phone through the helper on Dec 24, 2026, Music's log has one item put into its queue. What is heard at the change, and a second track put next, are to be established.
- **After the chosen track, Music goes on as Music does.** The product does not show Music's queue, and takes nothing out of it.
- **Nothing is muted.** In the trials no skipped track was heard: each was still at position 0 when Music left it. Music's `mute` is never set, because setting it puts Music's volume at 0 and clearing it does not bring the volume back.
- **Music must be fit to play.** With its volume at 0, Music does not start. And Music can be left "paused" with no current track, where every play does nothing. The helper checks for both before a sequence, says which it found, and does not send the sequence into either. It also looks for an alert of Music's own on the Mac's screen. Music plays nothing while one stands, and acts on everything it was sent when the alert is closed, however late. So nothing that plays is sent into an alert, a sequence that meets one ends there, and the handset is told that Music is showing a message at the Mac.
- **A station is played by its link alone.** Music starts one by itself, so the helper sends neither a stop nor a play after the link. It has begun when Music plays another track than before. Music's shuffle is left as it is, since a station has no order to keep. With that station on already Music goes on with what it plays, and the handset is told so. What Music does with the link while it is paused, stopped or closed is to be established.
- **Albums, stations and library items only, in the first release.** A link to an artist's page plays nothing. A library playlist of Apple Music's that reported no tracks left Music in the state above, so the product offers none until that is understood. A link to a radio station, with a play sent after it, did so once as well, and stations were left out until Dec 25, 2026 for that.

Still to be established: what is heard that Music's position does not show, the same on the Hi-Fi Mac with the DAC, and a track the catalog lists that Music cannot stream. And an alert that Music puts up by itself, met by the helper's check for one: on Dec 24, 2026 a Music that stood in an alert was sent three choices and played none, nothing told the remote that an alert was why, and Music acted on everything it had been sent when the alert was closed, nearly two hours later. The check was written that day and has seen only an alert put up in Music for the purpose.

## 5. The format on display

The format belongs to RateCue. The product shows it and does not interpret it.

- **Same values, same certainty.** The handset shows the rate and bit depth RateCue shows, as text in RateCue's form, such as `96 kHz / 24-bit`. A format RateCue confirms is shown as confirmed. One RateCue gives as an estimate is shown as an estimate, with `≈`. Lossy and Dolby Atmos are shown as RateCue shows them.
- **Never a format of its own.** The product does not work out a format from the catalog, from Music's track rate or from the device. When RateCue has none, the handset has none.
- **Never stale.** When RateCue is not running or its status is older than five seconds, the handset shows no format and says why.
- **The next track's format** is shown when RateCue has it, marked as what Music has prepared and not as what is playing.
- **The device's format** is shown beside the track's when RateCue has a device chosen, so that a mismatch can be seen from the chair.
- **RateCue's warnings are passed on,** in RateCue's words: Music's volume below full scale, another rate switcher running, the log helper not running.
- **No format in search results.** Apple's public search service does not give one. The format is known when the track plays.

## 6. Music's volume

Music's volume slider is a digital control. Below 100% it makes every sample smaller before the audio reaches the device, and RateCue warns of it while it sets the DAC. The iTunes Remote app's slider moves this control.

- **The app has no volume slider by default.** The Hi-Fi's own volume control is the one to use.
- **The app shows when Music's volume is below 100%,** and offers one action, to set it to 100%. It asks before doing so, because the system may then play louder.
- **At 0% it says more:** Music will not start playing until the volume is raised.
- **A setting may add a slider** for a listener who wants one. It is off by default and says what it costs.
- The phone's volume keys do not change Music's volume unless that setting is on.

This default is a [decision for the owner](PLAN.md#decisions-for-the-owner).

## 7. Security and privacy boundaries

The helper can start and stop music in someone's home and sends what they type to Apple. A handset is an old phone that no longer gets security updates. The boundaries follow from both.

- **Home network only.** The helper listens on the local network. It never opens a port on a router or registers with a service. It serves this Mac and private addresses only, and closes a connection from any other address before reading from it, which is what a connection routed in from outside would have.
- **Nothing without pairing.** Until a handset has paired, the only thing the helper will do for it is pair. A helper that has no pairing and encryption yet listens to its own Mac only.
- **Pairing starts at the Mac.** A handset cannot begin it. The person at the Mac asks the helper to pair, and the helper shows a code for two minutes. The code works once.
- **Every connection is encrypted and the helper is identified.** At pairing the handset records the helper's certificate, and afterwards it talks to no other.
- **Each handset has its own key, and it can be taken away.** The Mac lists the paired handsets, 16 at most, and can remove any one. A removed handset is told so, its connections are closed, and its key is refused from then on. The helper keeps no handset's key, only the SHA-256 of each, so a reader of its files cannot act as a handset.
- **The helper's own certificate and key are in files only its account can read,** and not in the keychain. A keychain asks the person at the Mac before a changed program may use a key, and the Hi-Fi Mac has nobody at it. So the helper's key is as safe as the account that runs it, and no safer.
- **A handset can do only what the protocol offers.** It cannot run a command, read a file, change a setting of the Mac, of Music's library or of RateCue, or reach anything on the Mac but the helper. In the library it can change two things: the star of the track that plays, and that track added to one of the listener's playlists.
- **The access to Music's window is wide, and is used for one thing.** With it a program can read and work the interface of an application as a person would. The helper uses it on Music alone: it finds the row Music has selected and chooses Play Next from that row's menu. A handset names a track and no more, as for a track to play. On macOS 27.3 the access is given for one application at a time, and the helper is given Music only. The owner of the Mac can leave it out, and loses Play Next alone.
- **The helper runs as the listener, never as root.** Installing it needs no administrator unless macOS asks for one to let it accept connections.
- **What leaves the home.** Search text goes to Apple's public search service, with the country of the store, and with no identifier and no account. So do the title, artist and album of a playing track of Apple Music's catalog whose cover the helper does not know: a track put next before the helper was started again, or one started at the Mac. That service then sees which track of the catalog plays. A track of the listener's own library is never asked for there. A request for the listener's Home goes to Apple Music, in the name of the account Music is signed in to at the Mac, with what Apple's own framework adds to say which developer's program asks and for which listener. It goes only while Home is turned on at the Mac, only when a handset shows its Apple Music list, and no more often than every ten minutes. The stations kept at the Mac are given with nothing asked of Apple: the link of one that is chosen goes to Music, and Music asks Apple for the station, as it does for one chosen in its own window. The address of an album's cover goes to Apple's image host when a handset shows a playing track of Apple Music's catalog, or a line of the catalog in a list, with no identifier and no account: that host sees which covers are asked for, and so which album of the catalog plays and which albums a search brought up. A request for the list of the project's releases goes to GitHub while the check for updates is on at the Mac, with no account and no identifier. Nothing else leaves: no listening history, no library content, nothing more of what is played or searched for, and nothing is written to the account. The handset itself needs no internet access, and may be kept on a part of the network that reaches only the helper.
- **Apple Music's Home is off until it is turned on at the Mac, and is turned off there.** The helper has a switch of its own for it, which no handset can turn. While it is off the helper sends Apple nothing in the account's name, and everything else works as before. macOS may also ask the person at the Mac whether the helper may use Apple Music, and the helper keeps to its answer. That answer is not what the helper relies on: [the plan](PLAN.md#apple-musics-home) has a helper that was told it had macOS's leave with nobody asked. The helper sees no token and keeps nothing of the account, and what Apple Music picked is in no log.
- **What is kept.** The helper keeps its certificate, the paired handsets, its settings, the stations kept for the handsets, and a short log of its own actions for diagnosis. It keeps no history of what was played or searched. The log holds no search text. Pictures are kept in memory alone, until the helper ends.
- **A listener's own station stands for that listener,** by its identifier and mostly by its name. Both are in the helper's file, which only its account can read, and go to the paired handsets. They are in no log. Only the person at the Mac changes which stations are kept.
- **No analytics. The check for updates tells and installs nothing.** Until Dec 24, 2026 this page had no update check in the first release. The owner asked for one that day. The helper asks GitHub for the list of the project's releases, with no account and no identifier, when a handset or the person at the Mac asks and no more than once a day unless told to look now. It says which release is the newest and whether that is a later one than the helper. Nothing is downloaded and nothing is installed, by the helper or from a handset. A switch at the Mac turns the check off, and no handset can turn it. GitHub sees the address the request comes from, as any site does.

## 8. Acceptance criteria

Proposed targets, on the Hi-Fi Mac with the handset on the same Wi-Fi network. Each is confirmed or changed when it is first measured.

| Measure | Requirement |
| --- | --- |
| A transport command | Music has acted within 300 ms of the tap. |
| A change of track or of play state | On the handset within 1.5 s of Music's change. |
| The format | The handset shows what RateCue's status shows within 1 s of the status changing, and never shows a format RateCue does not. |
| Playing an album from a search result | Music is playing its first track within 5 s of the tap. |
| Playing a chosen track | The chosen track is playing, checked by title, within 5 s plus 1 s for each skip. A wrong track is never left playing without the handset saying so. |
| A track put next | Music has taken it within 5 s of the tap. The track that plays is not interrupted, and what was lined up plays after the track put next. |
| The library | The number of tracks, streams and playlists in the library is the same after any sequence of the product's operations as before. To be established for the star: Music has a setting that adds a favourite song to the library, as recalled, and with it on a track of the catalog marked from a handset would be added by Music. |
| Add to a playlist | The playlist has the track the handset showed when it was tapped, once, and no other playlist is changed. A track of the library is there within two seconds. A track of Apple Music that was not in the library is there within 12 seconds, and is in the library as well. Seen on Dec 24, 2026 at the development Mac: about one second, and 6.4 seconds. |
| The star | Music has the mark, or has lost it, for the track the handset showed when it was tapped, and for no other. At the development Mac it took under a second, once each way, on Dec 24, 2026. To be established on the Hi-Fi Mac: within what time. |
| RateCue | With the helper running, RateCue's own acceptance criteria hold as they do without it. |
| The helper at rest | Less than 1% of one CPU core and less than 30 MB of memory, as Activity Monitor counts it, with a handset connected and Music stopped. |
| Pairing and access | Without a paired key, no request is answered but a pairing started at the Mac. Five wrong codes end the pairing. |
| A handset left alone | After the helper, Music or the network has been away and come back, the handset is connected again within 10 s without being touched. |

The first release is reported with the Music version, the macOS version and the handset it was tried on, and with what was not tried.
