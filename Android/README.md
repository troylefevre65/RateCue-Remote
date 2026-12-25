# The Android app

The remote itself: pairing, Now Playing, the transport controls, the format as RateCue reports it, and the state of each piece, which is milestone [M5](../PLAN.md#m5-the-android-app-transport-and-format). And the library, where the listener searches Apple Music and the library on the Mac, goes through the library by artist, album, genre and composer, and chooses what to play, which is [M6](../PLAN.md#m6-the-android-app-search-and-play) and was begun on Dec 22, 2026.

**To put the app on a phone without building it,** [INSTALL.md](INSTALL.md) has the steps, written for somebody who has not installed an app from a file before. It takes a released app, which is a release of this repository whose name begins "App". The owner gave the word for the first on Dec 25, 2026.

As written on Dec 22, 2026, the app builds, its tests pass, and it has been run on the owner's HTC One A9 and on emulators of Android 6 and Android 17, against a stand-in for the helper. On the phone it has paired with the real helper on the Hi-Fi Mac and shown what played there. The library has run on emulators against the stand-in. On the phone a search, the playlists, the library's own lists and a playlist's tracks have been read from the real helper, and the owner has chosen songs there and begun a playlist, each of which played. Play next for a song and Shuffle for a playlist are in the app since that day, and in the build on the phone. The owner tapped each there against the helper that was on the Hi-Fi Mac until that evening, and the app said that the helper on the Mac does not have it yet, with nothing at the Mac changed. The helper with its half of both is on that Mac since 16:51 that day. On Dec 23 [a script](#tried-by-a-script) tried both from the phone against it. The helper took a track to play next, and whether Music then played it next was not shown that day. On Dec 24 the owner put a track next from the phone, and Music's log at the Hi-Fi Mac has it put after the playing one. A shuffled playlist played without the helper saying that Music's shuffle is on. On Dec 24 a playlist the owner had play shuffled from the phone went on to another track by itself, by the same log. The phone has read one thing of the new half: how the helper says Music's shuffle stands. Both have run on emulators against the stand-in. Apple Music's Home has the app's half since Dec 23, 2026: the Apple Music list shows it where nothing is searched for. The helper's half was written the same day and is on the Hi-Fi Mac since that evening. Apple does not know that helper yet, so it gives no Home, and says so in plain words that the app shows after its words for searching. The app reads the helper's examples of it, and has run on the emulators against the stand-in, which answers in the helper's codes and words. Nothing of it has met Apple. The build with it is on the phone since 17:28 on Dec 23. The owner opened its Apple Music list once, at 18:01, and what it showed was not read. Since 18:36 the phone has the build that also reads Music's repeat and waits longer for Home. Since 20:38 it has the one that says how to search before it says why there is no Home, and a search of Apple Music from it brought songs from the real helper. Since 10:06 on Dec 24 it has the build that dims the tracks Music goes past in a list. The helper that marks them is on the Hi-Fi Mac since 10:25 that day, and the phone has not been looked at with it. [What was seen and what was not](#what-was-seen-working-and-what-was-not) says which is which.

## What it holds to

- **It works no format out and remembers none.** The format on the screen is the text the helper sent from RateCue's status, with RateCue's own words for how sure it is. When the connection is lost the track, the format and the notices go, and the line at the top says what is happening.
- **It plays nothing, and changes one thing in the library: the star.** It sends the transport commands, a position, Music's volume set to 100% after asking, the words of a search, and what the listener chose to play: now, after the track that plays, or, for a playlist, shuffled. Since Dec 24, 2026 it also sends the star of the track that plays, set or taken off, which the owner asked for knowing that it changes the library. It has no volume slider.
- **It sends no tap again by itself.** A choice goes out when it is tapped and at no other time, as the [protocol](../PROTOCOL.md) asks: a Music that was slow may still act on what it was sent. What the app asks for again by itself are lists, which change nothing Music does.
- **Home network only.** It connects to private addresses and to nothing else, and a pairing link that names any other address is refused.
- **Nothing without pairing.** The helper is known by its certificate, kept at pairing, and no other certificate is accepted afterwards. The token is sealed with a key in the phone's key store and is left out of backups.
- **It is quiet when it is not looked at.** The connection is held only while one of its screens is on show.
- **No analytics, no Google services, no account.** Its permissions are the network and, for the QR code alone, the camera.

## How it looks

Now Playing is arranged after Apple's Remote app for iOS, which this is to be used in place of, at the owner's wish:

- **The track's picture, as large as the screen allows,** with the position under it: the time gone at one end and the time left at the other.
- **The format in a small rounded place under the two times,** as Music has for its Lossless mark: one line, green where RateCue confirms it and amber where it is an estimate. Until Dec 24, 2026 it was between the two times. With the phone on its side it is under the track's names.
- **A mark for shuffle at the format's left and one for repeat at its right,** since Dec 24, 2026. Each shows what the helper says of Music: in the accent colour on a round place while it is on, dim while it is off, and the mark for repeat has a 1 in it for a repeat of one track. A tap on shuffle asks the helper to turn it on or off. A tap on repeat asks for the next of off, everything and the one track. The mark changes when the helper's state says Music has changed, and not at the tap. A helper that does not say the one or the other has no mark for it, and the format stays in the middle. Each mark is read out with what a tap does: "Shuffle is off. A tap turns it on."
- **The ground takes a colour from the picture,** since Dec 24, 2026. The colour is the picture's average, made deep in the dark look and pale in the light one, so far that the dim words keep a contrast of 4.5 to 1 on it. It is at the top, under the system's bar too, and has given way to the look's own ground two thirds of the way down. It comes over 450 ms when the picture changes. With no picture, and with no handset paired, the ground is the look's own.
- **A sweep across the picture goes to the next track or to the one before,** since Dec 24, 2026: to the left for the next, to the right for the one before. It counts when it is quick, 56 dp across or more, and twice as far across as up or down. A slow drag and a move up or down ask for nothing. The picture gives way the way it was swept and comes back, and the next picture is shown when the helper names the track.
- **A tap on the picture puts the star in the transport's place,** since Dec 24, 2026, and another tap brings the transport back. The owner asked for it that day, so that the star takes no room from the controls: "when you tap the album art it removes the controls and gives accessory functions". It comes in the transport's own room, and nothing else on the screen moves. The star is the first of those functions, and Add to playlist, which the owner asked for the same afternoon, is the second. They stand side by side, each a mark with a few words under it. Shuffle and repeat stay beside the format, where they are seen without a tap: that is the PC session's choice, said to the owner, who has not answered it. The transport is there whenever the screen is come back to, after another screen and after the phone has slept. A phone that is turned keeps what it had.
- **The star says whether the track is a favorite in Music,** as the helper last read it: filled, in the accent colour, with "Favorite" under it, or drawn empty and dim, with "Not a favorite". A tap asks the helper to mark the track, or to take the mark off. It is the one thing the app changes in the listener's library. The star changes when the helper's state says that Music's mark has, and not at the tap. Until then it is not to be tapped again: it is closed, with "Asking Music…" under it, from the tap until the state says the mark is as it was asked for, the track is another, or ten seconds have gone since the helper's answer. Until the evening of Dec 24, 2026 it was open again at the answer, and [the star of 15:48 that day](#what-was-seen-working-and-what-was-not) has what came of that. The helper is told which track by the name of its picture, and marks nothing when Music has gone on to another. The app then says the helper's words: "Music has gone on to another track. Nothing was marked." A track the helper says nothing of has no star, and words in its place: "The helper on the Mac did not say whether this track is a favorite." That is every track with a helper built before the star. "Favorite" is Music's own word for the mark, and the star is drawn here.
- **Add to playlist puts the track that plays into one of the listener's playlists,** since the evening of Dec 24, 2026. The owner asked for it that day: "I want to add an, Add to playlist feature. Exposed by the tap album art." The app asks the helper for its playlists as the functions come on show. A tap on the mark lists the ones the helper says take a track, each by its name with its count of tracks under it, and a tap on one asks the helper to add the track. It is the second thing the app changes in the listener's library. The helper is told which track by the name its picture had when the list was opened, so a choice made after Music has gone on adds nothing, and the list goes when the track does. What was done is said at the top in plain letters, as "Added to" and the playlist's name. What was not is said in the helper's words, as a warning is: "The track is in that playlist already. Nothing was added." A playlist Music fills by a rule of its own is not offered. With no playlist that takes a track the function has no mark, and words in its place: "The helper on the Mac names no playlist that takes a track." That is every library with a helper built before Add to playlist. No playlist is made, renamed or emptied from the app, and no track is taken out of one. **A track of Apple Music that is not in the library goes into the library first,** since Music adds no track to a playlist from outside it, as the development Mac found that evening. The helper asks Music to put it there and waits for it, which took Music between four and six seconds there. The function is closed meanwhile, with "Asking Music…" under it, and the app then says "Added to" the playlist's name "and to the library." The app waits seventeen seconds for that answer, where it waits thirteen for others: the helper waits twelve for Music, and its own words for a track that was not there in time are the ones to show. What the Mac is asked meanwhile waits behind it, and the helper refuses what has waited five seconds, in its own words.
- **A tap on the format opens the rest:** RateCue's words for how sure it is, then the next track's format and the device's. A second tap closes it. The owner asked for the picture to have more of the screen and the format less.
- **A reason for there being no format is not behind a tap.** With RateCue not running, the place says "No format" and the reason is under the track.
- **The title, and under it the artist and the album,** in the middle.
- **Three plain marks for the transport,** each in a large place to tap.
- **No volume slider** where the Remote app has one. A notice says when Music's volume is below 100%, and offers to set it.
- **An alert in Music is said as a notice,** in the helper's words: "Music is showing a message on the Mac's screen, and plays nothing until it is answered there." The app has the words since Dec 24, 2026, ahead of the helper that gives the notice, which is in the development Mac's pull request 52. A choice or a tap on the transport that such a helper refuses is said in the helper's words, as every refusal is. A build before this one says of that notice that it does not know it, by its name. No helper has sent the notice to the app, and the stand-in does not.

Settings is a list in groups, each group a card under its heading, and pairing has the same flat buttons and fields with rounded corners.

Settings says which helper the phone is connected to: its version, and under it the commit the helper was built from, since the evening of Dec 23, 2026. Every build of a version says that version, so the commit is what tells one build from the next. The helper says it at `hello` when its build wrote it down. For one whose build did not, as every helper made before that evening, the line is "Not said by this helper".

Settings says what is released, since the evening of Dec 24, 2026, in a group of its own, "Updates". The owner asked for a check for updates that day. The app asks the helper, which looks where the project is published, and asks nobody else. It fetches nothing and installs nothing.

- **"Helper"** says which helper is on the Mac and whether a newer one is released, as the helper itself compares them. For the helper's own example, which is made up, the words are: "A newer helper is released: 0.3.4 (build 220), built from bbbbbbb, of Dec 20, 2026. The one on the Mac is 0.3.3 (build 210), built from 34e1f07." Or that no newer one is.
- **"App"** holds this app against the newest released one, by its version: a newer one is released, this one is the newest, or this one is later, as a build under way is. Where the versions are the same and the commits are not, it says both commits and calls neither the newer. While no app is released it says "No app is released."
- **"The Mac last looked"** has the time. The helper keeps what it found for a day, and "Look for updates now" asks it to look afresh, which it does not do within five minutes of its last look.
- **When there is nothing to say, the helper's words say why:** "The check for updates is turned off at the Mac.", or that the place the releases are published did not answer, or that it was asked too often. What was found before stays on show when the releases could not be looked at again.
- **With a helper built before the check,** Settings has no such group and no button.
- **It is said in Settings and nowhere else.** A release that is out is no fault, and nothing on Now Playing or in the lists says anything of one. Settings asks when it is opened and when the connection comes back while it is open. Nothing is asked by a clock.

The picture draws back a little while its track does not play. The marks and the rest are drawn here: nothing of Apple's is in the app. The app's own mark, on the launcher, is four upright bars with round ends, each shorter than the one before and the last a dot: a play mark drawn in four steps, green on a ground that is nearly black. It is there since Dec 24, 2026, drawn for the app and the helper as one, and [whether it stays is the owner's to say](../PLAN.md#decisions-for-the-owner). The dark look is the default, as the [specification](../SPECIFICATION.md) asks, and Settings has a light one.

### The library

The mark at the top left of Now Playing leads to the library, where Apple's Remote has "Back". The screens lie side by side: the library, what was opened from it, Now Playing.

- **Three lists, chosen along the foot:** Apple Music, Library and Playlists, each with a mark over its name, under the bar. They are there since Dec 24, 2026, as Apple's Remote has them, and were at the top before. What is searched for is at the top. With the phone on its side they are at the left, one under the other, as they were.
- **Apple Music is searched for songs, for albums or for artists,** and the library on the Mac for all three at once, with the same words. A search goes out when typing has paused for 400 ms or at the keyboard's search key, and not for every key. One that was answered is not sent again. Artists, and the library's albums and artists, are searched for since Dec 24, 2026.
- **An artist found in Apple Music opens on its albums,** as Apple Music lists them, and each opens as an album does. Under the artist's name is its main genre, where the search service gives one. An artist is listed and not played, so its line has no ways to play. The helper finds artists since Dec 24, 2026. One built before that is said so in plain words where artists are searched for, and not as a fault: "The helper on the Mac does not find artists yet. It finds songs and albums." The app does not ask that helper for artists again until it connects anew.
- **What the library has for the words comes in groups:** Artists, then Albums, then Songs, each under its name, and a group with nothing in it is left out. An artist or an album found opens as it does from the library's lists. The app sends one search for each kind, as the protocol has one kind to a request. A helper built before Dec 24, 2026 searches the library for songs alone and refuses the other two. Its songs are then shown as one list with no name over it, and nothing is said of the two refusals.
- **With nothing searched for, the Apple Music list has Home:** what Apple Music has picked for the listener, in sections under Apple Music's own titles. An album of it opens as one found by a search does. The helper gives the lines it plays, which are albums of Apple Music's catalog. Where a helper is set to name what it does not play, the app lists those lines dimmed, and they are not to be tapped: Apple Music's playlists and stations, and albums of the listener's own library. Home is asked of the helper with a request of its own, which the helper has since Dec 23, 2026, and no installed helper yet. The app asks Apple nothing itself. [The plan](../PLAN.md#apple-musics-home) has both halves.
- **Home is off until it is turned on at the Mac,** and the app then says so, after the words for searching and in the helper's own words: "Search Apple Music for songs or albums. Apple Music's Home is off at the Mac. The helper's setup turns it on there." That is how every helper begins, and it is shown as plain words and not as a fault. The app asks again each time the list comes in front, and at a tap on the words. A helper built before the request is said so: "Search Apple Music for songs or albums. Home is not here: the helper on the Mac does not have it yet."
- **Searching comes first, whatever Home does.** The owner read "Apple does not know this helper yet…" on the phone on Dec 23, 2026, alone and in the colour of a warning where a search is typed, and said that searching Apple Music is the main point of the app. A search needs nothing of Home. So every reason the helper gives for having no Home is now said after "Search Apple Music for songs or albums.", in plain words: a Home that is off, a helper Apple does not know, which the helper answers the same way since that evening, and also `homeUnavailable`, which the helper keeps for an account that is not signed in, one with no subscription, and an Apple that does not answer. The words stay in sight while the helper is asked again, which is each time the list comes in front, and a tap on them asks. Only a helper that does not answer, an answer with no list in it, and a refusal in a code the app does not know for Home are still shown as a warning.
- **With nothing searched for, the Library list has the library's own lists:** Artists, Albums, Songs, Genres and Composers. Each opens a screen, and a line of it the next: an artist or a composer has its albums or its songs, a genre its artists, albums or songs, and an album its songs with their numbers. What was opened before narrows what comes after.
- **Playlists are the listener's own,** each with how many tracks it has. A playlist opens on its tracks: one button plays it from its top, a second, Shuffle, plays it in an order Music makes up, and a tap on a track plays that track. What follows it is the helper's to say: as the protocol has it since Dec 24, 2026, the playlist goes on from its first track, and a track further down plays by itself and Music stops after it.
- **Shuffle is asked of the helper with a request of its own,** and the bar at the foot says "Playing, shuffled." or why not, in the helper's words. The helper on the Hi-Fi Mac has the request since the evening of Dec 22. One built before it does not know it, and the app then says "The helper on the Mac does not have Shuffle yet. Nothing was changed."
- **A tap on a song plays it. A tap on an album of Apple Music opens it:** a button that plays it from its top, its tracks in order with their numbers, by disc where there is more than one, and "More by this artist", which searches Apple Music's artists for the artist's name and leads to those found, each opening on its albums. With a helper built before it found artists, it searches the albums for the name, as it did until Dec 24, 2026. A tap on a track plays the album from that track.
- **An album of the library has no such button.** The helper plays a track of the library by itself, and the screen says so: "A track plays by itself. Music lines nothing up after it." Until Dec 24, 2026 it said that Music went on in its own order of the library. Music's own log at the Hi-Fi Mac on Dec 23 has the one track lined up and nothing after it. What is heard when such a track ends was not listened for.
- **A song's line ends in a mark of three dots, which opens two choices:** Play next and Play now. A press held on the line opens them too. Play next asks the helper to put the song after the track that plays, with what Music was on going on after it, and the bar at the foot says "Plays next." or why not, in the helper's words. Play now is the tap. The helper on the Mac has no such request yet, and the app then says "The helper on the Mac does not have Play next yet. Nothing was changed."
- **A list of the library, and a playlist's tracks, come 100 lines at a time,** the next as the listener nears the end of what has come. A mark at the top right has the list read from Music again.
- **A list of the library has its letters down the right edge,** where the helper says where each letter begins, which it does since Dec 24, 2026, and where the list has 20 lines or more and more than one letter. A finger on a letter, or drawn along the edge, brings the list to the first line under that letter: the app asks for the page at that place and shows it, and the lines before it come a page at a time when the list is drawn back down. `#` is for what begins with no letter. Where the edge is too short for every letter, as with the phone on its side, some are written and the ones between are dots, each with its share of the edge to be touched. The songs of one album have no letters: they are in the album's order.
- **What Music has no name for is called "No artist" or "No album".**
- **A track Apple Music does not stream is listed, dimmed, and not to be tapped.** The helper does not play it.
- **A track Music goes past in a list is dimmed and says why,** where its artist would be, by what the helper's list says of it since Dec 24, 2026. "Not ticked: a list goes past it." is for a track whose tick is off in Music: a tap still sends it, and so does Play next. "Music has no file for it." is for a track Music holds as a file and has no file for: it is not to be tapped, as the helper sends Music nothing for it. A helper built before that day marks no track, and every track is then shown like any other.
- **A playlist with no tracks is listed, dimmed, and not to be tapped,** by the count the helper gave. The helper stops Music before it plays a choice, and would have nothing to start.
- **The track Music has is marked** where it is among the lines.
- **A bar at the foot says what becomes of a choice,** a stage at a time as the helper reports it: "Opening the album…", "Starting…", "Skipping to track 2 of 3…", "Playing.", or why it failed, in the helper's words. Otherwise it names what plays. A tap on it leads to Now Playing, which has the same words in a line at its top. From an album or one of the library's lists, Now Playing comes over that screen, and its way back leads to it as it was left.
- **The bar has the playing track's picture, and marks for play or pause and for next,** since Dec 24, 2026. The picture is the one Now Playing has, small and with rounded corners, and the track's title and artist are on one line each beside it. The two marks are there while a track is named, Music can be asked, and no choice is under way. While the bar says what becomes of a choice it has the words alone, on as many lines as they take. With the phone on its side the bar is narrow, and has the mark for play or pause and not the one for next. What the helper refuses of a tap on a mark is said in the bar, in the helper's words.
- **A list that did not come says why,** in the helper's words, and a tap on the words asks again. Told to wait by the search service, the app says for how long and searches again by itself. A list that was refused because Music was not open, or not answering, is asked for again when the helper says Music is there.
- **A helper built before the library's lists is said to be older than the app,** where one of them is asked for. A playlist is still played by its button there.
- **No line has a format.** RateCue has one for what plays and for nothing else.
- **A line of Apple Music has its album's cover,** small, at its left, since Dec 24, 2026: a song or an album found by a search, and an album of an artist. An album of Apple Music that is opened has its cover beside its title, larger, and its tracks have none, being all of the one album. The helper names the cover in the line since 0.3.2, and the app asks the helper for it by that name. The app asks Apple nothing itself. [The covers in the lists](#the-covers-in-the-lists) has when it asks and what it keeps.
- **A list in which no line names a cover is as it was,** with no place kept for one: the artists found, every list of the library, the playlists and their tracks, Home, and everything from a helper built before 0.3.2. Where some lines of a list name a cover, a line that names none has a plain square in the cover's place, and so has one the helper then has no picture for.

What is searched for and what was found are kept while the app runs, so they are there after Now Playing, after the phone was turned, and after it slept. With the phone on its side each screen has a second arrangement, with the list at the right.

Apple's Remote also has Up Next, which is not here, and Play Next for a track, of which the app has its half and the helper its own. [The plan](../PLAN.md#play-next) says why, what the app sends, and how the helper has Music do it.

### The track's picture

The helper names the picture in the state, and the app asks for it by that name. Against the real helper that was not enough: Music gave the picture of an earlier track under a new track's name. So `PictureWatch`, in `core`, holds a rule:

- **A new track is asked about three times:** at once, 2.5 seconds after the answer, and 8 seconds after the next. Music may have the picture only after a moment.
- **A picture is known by what is in it.** One that differs from the one on show replaces it.
- **The picture last shown is not shown for another album.** The track then has no picture, which is better than the wrong one.
- **A track that is gone from the state and back has its picture back with it,** without a wait, and is not asked about from the start. On one connection a track with a picture is asked about three times and no more.
- **A track of the album whose picture was last shown has that picture at once,** when the album and the artist are the same. The picture does not go between two tracks of an album, and it is there when the phone is woken on a later track of the album it slept on. The helper is asked all the same, and a picture of the track's own takes the album's place.
- **A track with no picture on show is asked about again every 20 seconds while it stays,** fifteen askings at most on one connection, in case Music comes to have one.

A track that has no picture has a faint mark of two notes in the picture's place, which says that none came. An empty place said nothing.

Since helper 0.3.1, of Dec 24, 2026, a track of Apple Music's catalog that was chosen or put next from a handset has its album's cover from Apple, by way of the helper, and Music is not asked for it. [The protocol](../PROTOCOL.md#the-picture) has it. The app asks the helper as before and keeps its rule, which the pictures that are Music's still need.

That was not all either. The helper keeps the albums it looked up in memory, and one that is started again, as at every install of a release, has them no more. A track put next before such a start then played with the cover of what had played as it was put in: the owner saw it on Dec 24, 2026, and [what was seen](#what-was-seen-working-and-what-was-not) has the record. So since that day the app does one thing more for a track that was chosen on the handset:

- **It keeps the cover's name of each song it was asked to play or to put next,** from the line of Apple Music the song was chosen from, and of each track of an album played from its top. `ChosenCovers`, in `core`, keeps them under the song's title, artist and album.
- **A track that plays with those words is asked about by its line's cover,** and not by the track's own name. The helper gives a cover by its name whatever Music holds, and a cover's name stays good when the helper is started again.
- **The names are kept in a file in the app's cache,** for two hundred songs at most, so that a track put next has its cover when Android closed the app before the track played. The file is the paired helper's, and is deleted with the pairing.
- **Every other track is asked about by its own name, as before:** one started at the Mac, one chosen from the library or from a playlist, whose line names no cover, one that another handset chose, and one that Music has in other words than its line had.

No picture of a playing track is kept on the phone. The one on show is held in memory, with the picture's mark for the track last asked about, and nothing is kept under a track's name from one play to the next.

The log of a debug build has a line for each track and one for each answer: the picture's name, whether the state has the track from the catalog, the bytes that came with their mark, and whether they were shown. A track that is asked about by its line's cover has both names there. The records of pictures further down were read from it. It says whether a track is from the catalog since Dec 24, 2026.

The rule cannot tell a wrong picture that is the first the app is given after it starts. And it cannot supply a picture the helper does not have: against the real helper, of eleven tracks in one quarter of an hour, five had none. [What was seen](#what-was-seen-working-and-what-was-not) has the count.

### The covers in the lists

The helper names a cover in a line of Apple Music, one name for an album and for each of its tracks, and gives the picture when it is asked for by that name. [The protocol](../PROTOCOL.md#the-picture) has it, since helper 0.3.2 of Dec 24, 2026. The helper closes a connection that sends more than forty requests in two seconds, and a list has a dozen lines in sight and may be drawn past many more. So `CoverWatch`, in `core`, holds a rule for when the app asks:

- **Three askings at a time, and eight in a second.** What is over that waits its turn.
- **The cover wanted last is asked for first.** It is the one in sight.
- **A line that has left the screen before its turn is not asked for.** Twenty-four covers wait at most, and the one that has waited longest gives way.
- **The lines of one album share one asking and one picture.**
- **A cover the helper has no picture for is not asked for again on that connection.** A new connection asks anew.
- **An asking that got no answer is made again** when its line is next drawn.

A line's cover is asked for at 200 pixels, and an opened album's at the size of its place, rounded up to a hundred: 300 on a screen like that of the HTC One A9 held upright. The line's picture stands in that place until the larger one has come.

The covers that came are kept: in memory, up to 6 MB of them, and as files in the app's cache folder, 400 at most, which Android may empty when the phone is short of room. A list seen before has its covers at once and asks the helper for nothing, also after the app was closed. That spares the helper's searches: one that was started again has to look an album up to give its cover. The files are kept under the paired helper's certificate, and those of a helper that is forgotten, or that another takes the place of, are deleted. No cover is in the app as it is installed.

The log of a debug build has a line for each asking: the cover's name, the size, the bytes that came or the helper's words for having none, and how long the answer took.

## Where things are

```
Android/
  core/      Kotlin with no Android in it: the protocol's messages, the state, the session and its
             reconnecting, pairing, the rules for a search, a choice, a list that comes in pages, Home,
             the track's picture, the covers of a list and of what was chosen, and the words the app says. Tested on
             this computer.
  link/      The connection: a WebSocket over TLS that accepts the paired helper's certificate only.
  standin/   A stand-in for the helper, for where there is no Mac. Not part of the app.
  app/       The app: six screens on the platform's own views.
  checks/    A script that tries the app on a device with nobody at it. Not part of the app.
```

`core`'s tests read the example messages in [`Protocol/fixtures`](../Protocol/fixtures), as the helper's tests do. `link`'s tests run against the stand-in over a real encrypted connection on this computer.

## Building

It needs a JDK, 17 or later, and the Android SDK with platform 37.0. Android Studio brings both. `ANDROID_HOME` names the SDK, or `local.properties` does.

```sh
cd Android
./gradlew build                 # every module's tests, lint, and the app in both variants
./gradlew :app:assembleDebug    # the app alone: app/build/outputs/apk/debug/app-debug.apk
./gradlew :standin:installDist  # the stand-in: standin/build/install/standin/bin/standin
```

`Scripts/check.sh` is the helper's check and runs on a Mac. `./gradlew build` is the app's, and runs wherever the SDK is.

The build writes into the app the commit it is made from, since Dec 24, 2026, and whether files under `Android` differ from that commit. Settings has it as "App's commit", under the app's version, and says "with changes since" after it for a build of work not yet committed. Outside a clone, or where git is not to be had, Settings says that it is not known. So commit first and build after, for a build that is to be put on a phone. The check for a newer app, which the owner asked for on Dec 24, goes by the version first, and by this commit where the versions are the same.

A debug build writes to the phone's log what its connection does, each asking for a picture or for a line's cover with what came, what it asked and said of each choice, how many sections and lines of Home came, how the helper says Music's shuffle and its repeat stand each time either changes, and what it says of the star for each track, with each asking for the mark and what came, under the name `RateCueRemote`: `adb logcat -s RateCueRemote`. The name of what was chosen is left out, and so is every name in Home. A release build writes nothing. The phone's log is short. On the HTC One A9 it reached back three minutes, so what a tap was answered has to be read that soon after it.

A debug build is signed with a key made on the computer that built it. A phone takes an update only from that same computer: a build from another one is refused until the app is removed, and removing it forgets the pairing.

A release build is signed with the project's release key, since Dec 25, 2026. The key is kept outside the repository, on the PC, and Gradle's own properties for the user, `~/.gradle/gradle.properties`, name it: `ratecueRemote.release.storeFile`, `.storePassword`, `.keyAlias` and `.keyPassword`. Without them a release build is unsigned, as it was before. Every released app is signed with that one key, since a phone takes an update only from the key the app on it was signed with. A key that is lost cannot be made again: the phones that have a released app would have to remove it and install anew.

```sh
sh make-release.sh            # the tests, lint, and dist/RateCue-Remote-Android-<version>-<commit>.apk
sh make-release.sh --publish  # the same, published as the release app-<version>-<commit>
```

The first builds the app from the commit as it is, checks that it is signed with the release key, and writes the file with its checksum. It publishes nothing. The second is run on `main`, at the owner's word only, and makes the release that [INSTALL.md](INSTALL.md) sends a phone to: marked a pre-release, as the helper's are, with the build's number in its title, where the helper's check for updates reads it. A phone that has a debug build takes a released one only after the debug build is removed.

On Dec 25, 2026 the first was run on the PC at `2a1e890`. The file it made is signed in the two ways a phone from Android 6 on reads. It was searched, and has no name of the computer that built it or of that computer's user, and no path of theirs. It was installed from the file on emulators of Android 6 and Android 17, paired with the stand-in and connected, as [INSTALL.md](INSTALL.md#what-was-seen) has it. A release build writes nothing to the phone's log, and the emulator's log had no line of it. The owner gave the word for the first release that morning, and it is made from `main` with the second.

**The first released app is `app-0.1.0-e4e8d7a`,** "App 0.1.0 (build 1)", published at 09:41 on Dec 25, 2026 by that script, from `main` at `e4e8d7a`, with 264 tests passing and lint finding nothing. The script downloaded what GitHub has and it is the file that was made. Its code is that of the file tried on the emulators, built at `2a1e890`: the commits between them change the script and the pages alone. The released file itself has been installed nowhere yet.

The app compiles against Android 37 because OkHttp's Android library asks for that. It targets Android 16 (36) and runs from Android 6 (23), which the HTC One A9 came with. It does not target 37 yet: an app that does has to ask for leave to use the home network, and this one does not ask yet.

## Trying it without a Mac

The stand-in speaks the helper's protocol over TLS and pairs as the helper pairs. Behind it is a made-up Mac: a catalog of five albums, a library of 25 tracks, two of which its Music goes past, six playlists, and a Home that it makes up, of which it gives the albums, as the helper gives what it plays. It plays nothing, and the formats it reports are invented.

```sh
standin/build/install/standin/bin/standin            # this computer only, port 47826
standin/build/install/standin/bin/standin --network  # every interface, for a phone on the same Wi-Fi
```

Type `pair` and it shows a QR code, the same as a link, a six-digit code and a check number. `help` lists what else it takes: `play`, `next`, `report estimated`, `volume 70`, `shuffle on`, `ratecue quit`, `music quit`, `music stuck`, `forget ID` and so on, each of which the app should show at once. For the library it has `pace 2000`, which slows a play sequence so that each stage can be read, `music keeps`, with which Music goes on with the album it had, `music silent`, `search down`, `search limit 15`, which tells every search to wait that many seconds, and `pictures off`. With `pictures carried` its Music gives a track that was put next the picture of what played as it was put in, as Music gives it to a helper that has not looked the track's album up, until `pictures own`. For the library's lists it has `library large`, which makes the library 745 tracks, `library small`, `library add`, which adds a track as if at the Mac, and `helper older`, with which it answers as a helper built before the lists, until `helper newer`. `helper lists` makes it a helper that has the lists and neither Shuffle nor Play next, as the one on the Hi-Fi Mac was until the evening of Dec 22, and `helper shuffles` one that has Shuffle and not Play next. A helper without Shuffle leaves `music.shuffle` out of its state and does not know `shuffle`, and the stand-in does the same. `helper next` makes it a helper that has everything but Home, as the one on the Hi-Fi Mac was from the evening of Dec 22. `helper home` makes it one with Home that was made before the helper looked at Music's repeat: its state does not say the repeat, and a choice leaves a repeat of one track as it is. None of those says which commit it was built from, and `helper newer` says a made-up one. `helper newer` is the helper as it was until Dec 24, 2026: it finds no artists, searches the library for songs alone, and says of no list where a letter begins. `helper artists` makes it one that does all three and names no cover in a line, as the helper was until 0.3.2. `helper covers` makes it one that names them and has no star, as the helper was at 0.3.2. `helper star` makes it one whose state says whether the track is a favorite, and that takes the request for the mark, and has no Add to playlist, as the helper is at 0.3.3. `helper adds` makes it one whose playlists say which of them take a track, and that takes the request to add the track that plays, and has no check for updates. `helper updates` makes it one that says what is released, which is how the stand-in begins. Its seventh playlist is one its Music fills by a rule, which takes no track, and with `adding refused` its Music adds a track to none, until `adding taken`. A track that its library does not have, as every track of two of its five albums, goes into the library first, which its Music takes five seconds over, and the reply says so. With `adding late` its Music takes fourteen, which is longer than the helper waits, until `adding taken`. A track that was starred is in the library from then on. For the check for updates it has `updates helper`, `updates app` and `updates both`, with which a newer helper, an app or both are released, each with a made-up version and commit, `updates off`, as when the check is turned off at the Mac, `updates down`, as when the place the releases are published does not answer, and `updates limited`, as when it was asked too often, each until `updates none`, which is how it begins: no newer helper, and no app released. `star on` and `star off` mark the track that plays, as a person at the Mac would, and with `star unsaid` its Music does not say whether a track is a favorite, until `star said`. With `star slow` its Music takes four and a half seconds to make a mark that a handset asked for, after the helper has answered, as Music did for a track of the catalog on Dec 24, until `star quick`. One track of its first album is a favorite as it begins. Of its five albums one names no cover, and one names a cover that the stand-in then has no picture for. The pictures are the stand-in's own: a coloured square with the first letters of the album's title. It closes a connection that sends more than forty requests in two seconds, as the helper does. Its Apple Music has the artists of its five albums. `commit 77c95fa` sets what the stand-in says at the next hello, and `commit none` makes it a helper whose build does not say. `repeat one` sets the stand-in's Music to play each track again at its end, as a person at the Mac would, until `repeat off`. For Home it has `home off`, as when Home is not turned on at the Mac, which is how every helper begins, `home refused`, as when macOS has not let the helper use Apple Music, `home unregistered`, as when Apple does not know the helper, `home down`, as when Apple Music does not answer, `home empty`, and `home all`, with which it names the playlists, the stations and the album of the library that it does not play, each until `home given`. The codes and the words of its refusals are the helper's. It begins with Home given, so that there is something to see.

The stand-in's log has everything a handset asks that changes what its Music does: each choice, the transport as "A handset asked for next.", a new position and the volume, and why when one was refused. Its Music goes on to the next track when one ends, so `seek 176` in a track of 184 seconds has it end by itself eight seconds later. What the app sends then, if anything, is in the log.

- **An emulator** reaches this computer at `10.0.2.2`: type `pair 10.0.2.2` and hand the link over with `adb shell "am start -a android.intent.action.VIEW -d '<the link>'"`, or type the code into the app with that address given by hand.
- **A phone on USB:** `adb reverse tcp:47826 tcp:47826`, then `pair 127.0.0.1`.
- **A phone on Wi-Fi:** start the stand-in with `--network`, let this computer's firewall admit it, and scan the QR code. On Windows the firewall needs a rule that lets TCP port 47826 in to the Java that runs the stand-in. One for private networks and the local subnet is enough. `--no-window` keeps the code out of the system's picture viewer, for when that viewer goes on showing an older code: the picture is `pairing.png` in the stand-in's folder.

The stand-in does not announce itself with Bonjour, so the app's list of helpers found on the network stays empty with it.

## With the real helper

On the Mac, `ratecue-remote-helper pair`, as [INSTALL.md](../INSTALL.md#5-pair-a-remote) has it. In the app, **Pair with the helper**, then either:

- **Scan the QR code.** The link in it holds the address, the certificate and a secret, and nothing more is asked.
- **Type the code.** The app lists the helpers Bonjour shows, or takes an address by hand. The helper then shows itself by a certificate the app has no way to know yet, so the app shows the check number of that certificate and keeps nothing until the person says it is the number the Mac shows.

A pairing link opened from outside the app is always asked about before it is used, and the app does not offer itself to a browser for such links.

## Tried by a script

[`checks/remote-check.ps1`](checks/remote-check.ps1) runs the app through what a listener does with it, with nobody at the phone, and says of each thing whether it was seen to work. The owner asked for it on Dec 23, 2026, after a day of tapping for each trial. It runs in PowerShell on the computer the device is attached to, taps the app by adb as a finger does, and judges by the app's own log and by what the screens say. It needs a debug build, which writes that log, on a device that is paired.

```sh
pwsh checks/remote-check.ps1 -Target emulator                      # against the stand-in on this computer
pwsh checks/remote-check.ps1 -Target phone -Only connects,search,artists   # on the phone, and nothing plays
pwsh checks/remote-check.ps1 -Target phone                         # on the phone: PLAYS on the helper's Mac
```

| Check | What passes it |
| --- | --- |
| `connects` | The app, started afresh, connects, and Settings has the helper's version and its commit. |
| `search` | With nothing typed, the Apple Music list shows Home or says how to search, before anything else. A word typed there brings songs. |
| `search-play` | The first song found, tapped, is taken by the helper, and the helper says that it plays. |
| `artists` | A word typed with Artists chosen brings artists, and the first opens on its albums. It plays nothing. A helper built before it found artists, and a word Apple Music has no artist for, are a skip and not a failure. |
| `playlists`, `playlist` | The playlists come, and one of the first six opens with three tracks or more to tell apart. |
| `shuffle` | Shuffle is taken, the playlist plays, and the helper says that Music's shuffle is on. |
| `goes-on` | A track sent near its end goes on to another by itself, twice, with three different tracks in a row. |
| `in-order` | Play begins at the playlist's first track and goes on to its second, and the helper does not say that shuffle is on. On a phone the order may pass over tracks and must not go back: Music does not play a track that is not ticked, nor one it has no file for, and the helper's list does not mark them. `-Order` says which way to judge. |
| `play-next` | A track above the playing one, put next, is the one that comes when the playing track ends. Music would not have gone on to that one by itself. Where it can, the script takes a track that played earlier in the run, so one that Music can play. |
| `transport` | Next brings another track, pause and play show in the helper's state, and back puts a track at its start. The results name them `next`, `pause`, `play` and `back`. |

- **On a phone, everything from `search-play` on plays on the helper's Mac,** for some minutes. It puts a song and then a playlist of the library in the place of what Music had, and ends with Music paused. That is the owner's to ask for. `connects`, `search`, `artists`, `playlists` and `playlist` play nothing and change nothing at the Mac.
- **It does not start while Music plays,** unless `-EvenIfPlaying` is given. The first run on the phone did not look, and took the place of what was playing.
- **It does not tap a phone that somebody is using.** Before each tap it looks for a finger in the last twenty seconds, for the lock screen, and for the screen it expects in front, and stops when one is not as it should be. It wakes a sleeping phone whose lock is a slide, and puts it back to sleep. It sends Back to put the keyboard away only while the keyboard is up.
- **It writes no name of the owner's.** A track's name is compared where it is read and let go. The results have counts and places in a list. The app's log of a run on a phone has the helper's own words, which can name what was chosen, so the log and the results go to a folder outside the repository unless `-Out` says otherwise. `-Shots` keeps a picture of the Apple Music list there too.
- **It reads the app's log as it is written.** The phone's log is short: in the first run 45 seconds of the app's lines were lost between two readings, and with them what the helper said of shuffle then.
- **One session at a time.** The first run on the phone and the Hi-Fi Mac's own trials drove the same Music for two minutes, and what either saw in those minutes proves nothing.
- **It ends with 1** when a check failed or the run stopped, and with 0 otherwise.

`-Serial` names the emulator where it is not `emulator-5554`. A phone is the one device on USB and needs no name. `-Out` is the folder the app's log and the results go to, which is outside the repository unless it is given. `-Order strict` or `-Order loose` says how the plain Play is judged, where the script would go by the target. `-Shots` keeps a picture of the Apple Music list as it stands before the search, which on a phone can name what plays. `-Search` gives the word it searches for, which goes to the helper and from there to Apple's search. `-Artist` gives another word for artists. Without it the same word is used on a phone, and on an emulator a word that is in a name the stand-in has. `-NoRestart` leaves the app as it is found, and `-SleepAfter` puts the device to sleep at the end whatever it was at the start.

## What was seen working, and what was not

On the phone, an HTC One A9 with Android 7.0, reached through its USB cable, against the stand-in:

- **Installed, opened and paired** by the link, with the question first. The stand-in lists it as "HTC One A9".
- **Now Playing** with the picture, the position moving, and the format with the next track's and the device's.
- **Pause, play, next and back** tapped, and the position dragged to the middle of a track: each acted on by the stand-in.
- **Paused, a notice, three notices and Music not open,** each said. With three notices the picture gives up its room and the notices scroll over the transport.
- **Turned on its side, the back and next buttons were cut off** at the edges of the five-inch screen, which a wider emulator had hidden. The buttons now have sizes of their own for a screen on its side, and for one 320dp wide.

On the same phone over Wi-Fi, against the stand-in on a Windows PC:

- **Paired by the QR code,** read by the phone's own camera off the PC's screen. The phone said hello from its address on the home network and showed Now Playing, the track and its format, with the position moving. It was paired this way twice, the second time with its cable taken out.
- **The first two tries read nothing,** though the camera's picture of the code was large and sharp. The phone was held a little to one side of the code, so that one edge of the code was a tenth longer in the picture than the edge across from it. ZXing, which reads the code, then takes a wrong place for the code's fourth corner, and a third of the squares came out wrong. A frame is still given to ZXing first. Where that reads nothing, the app now reads the code its own way with ZXing's parts: it chooses the three corner marks itself, tries the sizes next to the one it counted, and puts the fourth corner where the code's alignment marks fit best. The pictures the phone's camera had taken are read by it.
- **That reading was tried on the PC** with 200 pairing links, each drawn square on and at seven slants, sharp and blurred. ZXing alone read 2237 of the 3200 frames. The app read all 3200, none of them as a link other than the one drawn, at 1 to 2 ms a frame.
- **With the phone on its side the scanner's picture was taller than the screen,** so that only the top of it was in view, and the phone was turned upright to pair. The scanner now has an arrangement of its own for a screen on its side: the whole picture, with the words and the button beside it. It was seen on the phone, and the scanning goes on when the phone is turned.

On the same phone over Wi-Fi, against the real helper on the Hi-Fi Mac, on Dec 22, 2026:

- **Before the phone was tried, the helper was looked at from the PC** as a handset with no pairing would see it. It was announced by Bonjour as "Hi-Fi Mac mini", with the first sixteen digits of its certificate's SHA-256. It took a TLS 1.2 handshake, which is all Android 7.0 has, accepted the subprotocol, and refused a hello with no token in its own words.
- **The phone found the helper by Bonjour.** The pairing screen listed "Hi-Fi Mac mini" with its address, by itself.
- **Paired by the QR code,** by the owner with the Mac and the phone in hand: the phone's camera read the code the helper draws in a terminal. The app keeps the helper's address, its name and the SHA-256 of its certificate, which is the one the helper showed the PC.
- **Connected,** with the phone's connection seen open to the helper's port on the Mac.
- **Now Playing showed the Mac's own track:** its title, artist and album, its picture from Music, its length, and the device's format from RateCue, 176.4 kHz / 24-bit. Music was paused, and the app said in its words that RateCue gives a format while a track plays.
- **A track playing,** after the owner tapped play on the phone: its names and picture, the format in green with "Confirmed by Music's decoder", the next track's format marked as queued, the device's format, and the pause mark. The position went from 2:22 to 3:36 in 74 seconds by the PC's clock.
- **The format's small place,** on the phone upright and on its side: closed, opened by a tap with the certainty and the device's format, and closed again. Upright, the picture is about 248dp across on the 360dp screen, and about 208dp with the format opened.
- **The picture did not change with the track,** which the owner saw. The app's log showed why: for two tracks from different albums, under two names, the helper gave the same 232,021 bytes, on every asking for three minutes. The helper keeps no picture and asks Music each time. For other tracks the right picture came at once. [The track's picture](#the-tracks-picture) is what the app now does about it. Once since, with the app just started, it showed the earlier album's picture for the new track: the one case the rule cannot tell.
- **The picture changed with the track,** half an hour later, with the build that holds the rule. The owner skipped a track, and three tracks one after another, the last two within 25 seconds, each had a picture of its own with the first asking, in 0.2 to 0.3 seconds. The last was looked at on the screen and is its track's. Before that the app had come back to the screen with the track it had left, and the picture was back at once, before the helper was asked.
- **The state came without its track for a quarter of a second, three times in one minute at worst,** with the connection up throughout. The helper's state has no track when its look at Music fails. Each time the app took the picture away and asked for it from the start. Two of those askings were answered only after ten seconds, each a fifth of a second after the track had gone again, and so each was followed by another. Once an asking had no answer in 13 seconds, and the track was away for 20. Other stretches of a minute and more had none of this. Whether Music was slow because it was being asked for the picture, or for a reason of its own, cannot be told from the phone. The app now asks less: [the track's picture](#the-tracks-picture) says how.
- **The picture was missing after the phone had slept,** which the owner saw. The app lets its connection go when the screen goes dark and connects again when the phone is woken. Its log from 10:26 to 10:41 showed that the helper had no picture to give: it answered "There is no picture for that." to every asking for five tracks of eleven, two to four askings each over 3 to 11 seconds. Three of the five were playing when the phone connected and two began while it was connected, so it does not turn on the waking. Five tracks had their picture with the first asking, in 0.3 to 0.9 seconds, and one of them had it again when the app was started 75 seconds into the track. One track was given the picture of the track before it on three askings, which the rule kept off the screen. Between 10:38 and 10:40 the tracks changed every 4 to 43 seconds, as when someone skips through a playlist. What the app now does is in [the track's picture](#the-tracks-picture). A picture the helper does not have can only come from the helper, and [the plan](../PLAN.md#for-the-helper-from-the-phones-first-morning-with-it) has what was seen, for a session on the Mac.

On an emulator of Android 6, 1080 by 1920, the HTC One A9's size, against the stand-in:

- **Pairing** by the link and by the typed code with the check number. A wrong code is refused in the helper's words and the pairing stays open for the right one.
- **Now Playing:** the track, its picture, the position moving, play, pause, next, back and a new position sent and acted on.
- **The format:** verified, confirmed by the decoder, reported by the decoder, estimated, lossy, Dolby Atmos, none while Music is paused, the next track's and the device's.
- **Each notice in words:** Music's volume below 100%, with the question before it is set; RateCue's log helper not running; another rate switcher; Music with nothing loaded.
- **Each piece away:** RateCue not running, Music not open, Music not allowed, Music not answering.
- **The helper stopped:** the screen is emptied and says so. Started again, it was found in about two seconds.
- **The handset removed at the Mac:** said, with the way back.
- **Both looks,** and the token found sealed in the app's storage.
- **Turned on its side,** as Now Playing is now arranged: the picture and the position at the left, and the track, its format, the notices and the transport at the right, all on the screen.
- **The camera failing** under the scanner is said, and the typed code offered. The emulator's own camera service crashes when its picture is asked for, which is how this was seen.

On an emulator of Android 17, 1080 by 2400, where the app is drawn under the system's bars: pairing by the link, Now Playing with a notice, Settings, and both looks. There too:

- **The screen turned off** and the handset leaves the helper; turned on, it says hello again.
- **The network taken away** and the screen is emptied and says the helper cannot be reached; given back, the app was connected again about four seconds later.
- **Larger text,** at 1.3 times, with the format and the transport still on the screen.
- **The QR code read by the camera.** The emulator was given a picture of the stand-in's code as what its camera sees. The code was read within half a second, and the app paired and connected, with the code upright, tilted by 25 degrees, and drawn light on dark. The camera was let go each time.
- **How near the phone has to be.** Upright, a code was read at a quarter of the width of the camera's picture, and not at a fifth. Tilted, it was read at two fifths, turned by 25 degrees, and not at a third, turned by 20.

The library, on an emulator of Android 17 and on one of Android 6 at the phone's size, against the stand-in, on Dec 22, 2026. [The plan](../PLAN.md#m6-the-android-app-search-and-play) has each with what was seen:

- **Searching:** Apple Music for songs and for albums, the library with the same words, a search that found nothing said with what was looked for, and the search key of the keyboard on the screen.
- **An album opened and a track chosen,** with each stage in the bar as it came and the list marking the track Music was on at each skip. An album of two discs, and one with a track that is not streamed.
- **The playlists:** one played, one chosen in the place of another under way, and an empty one, which Music did not start.
- **A song of the library,** played directly.
- **What fails, in the helper's words:** Music going on with the album it had, a search told to wait and sent again by itself, the search service away, Music not open, Music not answering, and the stand-in stopped and started again.
- **On its side, at the HTC One A9's size, and in both looks.**

The library's own lists and a playlist's tracks, on the same two emulators against the stand-in, later on Dec 22, 2026. [The plan](../PLAN.md#the-librarys-lists-in-the-app) has each with what was seen:

- **The five lists,** and the way down from each: an artist, its album and the album's songs; a genre with its three lists and an artist inside it; a composer; a compilation; the artist and the album with no name.
- **A song of an album chosen,** Now Playing over the album by the bar, and the way back to the album as it was.
- **A playlist's tracks,** the playlist played from one of them and from its top, and an empty playlist, which opens nothing.
- **A library of 745 tracks,** its Songs list run to the last line a page at a time, and a list read again after the library had changed.
- **A helper built before the lists,** and Music not answering, each said in words, with the list asked for again when it could be had.
- **On its side, and in both looks.**

Play next, on the emulator of Android 17 against the stand-in, still on Dec 22. [The plan](../PLAN.md#play-next) has each with what was seen:

- **The mark on each song's line,** in a search's results, an album's tracks, the library's Songs list and a playlist's tracks, and none on a line that opens.
- **The two choices,** by the mark and by a press held on the line. **Play next:** "Plays next." in the bar, and the track played after the one that was playing. **Play now:** the track played, as by a tap. **Cancel, and the system's way back:** nothing was sent.
- **A helper with the lists and without the request,** said in the app's words, with nothing changed at the stand-in.
- **What the stand-in refuses, in its words:** nothing playing to put the track after, and a play sequence still under way, which went on to its end.
- **On its side, and in both looks.**

On the emulator of Android 6, at the phone's size: the mark, a tap that plays, the choices by the mark and by a held press, "Plays next.", and the words for a helper without the request.

Shuffle for a playlist, on the emulator of Android 17 against the stand-in, still on Dec 22. [The plan](../PLAN.md#shuffle-for-a-playlist) has each with what was seen:

- **The two buttons on a playlist's screen,** side by side, and one under the other with the phone on its side.
- **Shuffle:** "Playing, shuffled." in the bar, then the first track of the order the stand-in made, marked in the list. **"Play playlist" after it:** the playlist's first track.
- **A helper without the request,** said in the app's words, with nothing changed at the stand-in. **A helper with Shuffle and without Play next:** the playlist shuffled, and Play next said not to be there yet.
- **Music not open,** said in the helper's words, and **Shuffle in the place of a sequence under way,** of which only the shuffle was spoken.
- **The log of a debug build,** which has what was asked for, how the stand-in answered and each of the words the bar said, with its time: for Shuffle and for Play next, each taken and each refused by a helper without it.

On the emulator of Android 6, at the phone's size and in the light look: the two buttons on one row, Shuffle taken and refused, "Play playlist" after it, and the phone on its side.

A shuffled playlist left to go on, on that emulator on the evening of Dec 22, with the build that is on the phone, after [the owner heard a track played again at its end](../PLAN.md#shuffle-for-a-playlist):

- **Shuffle on a playlist of seven tracks:** "Playing, shuffled.", and the first track of the order in the stand-in's log.
- **That track left to end by itself,** with the playlist's screen open: the second of the order began, the bar named it and its line was marked. The stand-in's log had no request from the app.
- **The second left to end by itself,** with Now Playing open: the third began, and again the log had no request from the app.
- **Next tapped on Now Playing:** "A handset asked for next." in the stand-in's log, and the fourth of the order.
- **No fault in the emulator's log.**

A playlist whose name takes two lines, with the phone on its side, after [the owner's phone had the foot of the bar below its edge](../PLAN.md#shuffle-for-a-playlist): on the emulator at the phone's size the build that was on the phone cut the last line of a refusal off, as the phone had. With the two buttons on one row the whole bar was on the screen, there and on the emulator of Android 17: Shuffle refused, Shuffle taken, and "Play", which is spoken "Play playlist". On a screen made smaller than the phone's, where the side has to scroll, the bar came into sight by itself when a tap had something said in it.

Apple Music's Home, on the same two emulators against the stand-in, on Dec 23, 2026. [The plan](../PLAN.md#apple-musics-home) has each with what was seen:

- **Home under the search field,** in its four sections: each album with its count and the mark of a line that opens, the playlists and stations dimmed, and words at the head of the list that say why.
- **An album opened from Home and played,** from its top and from its third track. **A dimmed line tapped:** nothing was sent.
- **A search made and cleared,** with Home back and not asked for a second time.
- **A Home that was refused, one that Apple Music did not answer for, and one with nothing in it,** each said, the first two with a tap that asks again.
- **A helper without the request,** said under the search field, with the search still working.
- **On its side, and in both looks,** with no fault in either emulator's log.

The stand-in named every line of its Home then. After the helper's half was written, the same day, the build that takes the helper's two new answers ran on the emulator of Android 6 against the stand-in as it answers now:

- **Home as the helper gives it:** three sections of five albums, none dimmed, and no words at the head.
- **Home not turned on at the Mac:** the helper's words after the words for searching, in the colour of plain words. It was asked again at a tap on the words, and when the list was left and come back to, with the words left in sight. Turned on in the stand-in, it came at the next tap.
- **macOS not letting the helper use Apple Music:** the helper's words for that, shown the same way.
- **Apple Music not answering,** in the colour of a warning, and **a Home with nothing in it:** "Search Apple Music for songs or albums. Apple Music's Home has nothing that the helper plays."
- **The stand-in told to name what it does not play:** four sections of eleven lines, with the words at the head, and the album of the library dimmed among the albums. A tap on it sent nothing.
- **No fault in the emulator's log.** The Android 17 emulator was not run with this build.

In the evening of the same day, on the emulator of Android 6 against the stand-in, with the build that shows the helper's commit:

- **Settings, under the helper's version:** "Helper's commit" and the stand-in's made-up one. With the stand-in told `commit none`, and with it told to answer as an older helper, "Not said by this helper". With a commit of changed files, its seven characters and `-dirty`. Each was read after a new start of the app, since the helper says it at `hello`.
- **The app's log** had the helper's version and its commit at each connection.
- **The helper's two new sentences for Home,** which came that evening: Home off, after the words for searching and in the colour of plain words, and Apple not knowing the helper, in the colour of a warning. Each took three lines at the phone's width.
- **No fault in the emulator's log.** The Android 17 emulator, the screens on their side and the light look were not run with this build.

Later that evening, by [the script](#tried-by-a-script), on the emulator of Android 6 against the stand-in:

- **Every check, three times,** before the search was among them: 11 of 11, the first time in 218 seconds.
- **A check that fails when the app would fail the listener.** With the stand-in told to be a helper that leaves a repeat of one track alone, and its Music at Repeat One, `goes-on` failed: the track sent to its end played again.
- **With the stand-in's Music playing at the start:** the run stopped before it changed anything and left Music playing. A run of the checks that play nothing went through and left it playing. With `-EvenIfPlaying` every check ran and passed.
- **With the build that says how to search first,** and the stand-in told that Apple does not know the helper: the Apple Music list read "Search Apple Music for songs or albums." and then the helper's sentence, in the colour of plain words, and took a tap. Every check passed, 13 of 13: the search for "blue" brought five songs within four seconds, and the first of them, tapped, played.
- **After the stand-in was brought over to the helper's new answer,** `homeNotAllowed` with "Apple does not know this helper yet, so there is no Home. That is mended at Apple's developer site, and nothing is wrong at the Mac.": `connects` and `search` passed, and the list said how to search first.
- **With Play next tried after the plain Play:** 13 of 13. The first track of the playlist was put next while its second played, and it was the one that came when the second ended. The plain Play and Play next passed again judged as on a phone, with `-Order loose`.

By the script on the phone, against the helper on the Hi-Fi Mac, on Dec 23. [The plan](../PLAN.md#the-app-tried-by-a-script) has each run with what it means:

- **19:55 to 20:01, every check there was then, which played on the Hi-Fi: 9 of 11.** The helper said version 0.2.0 and commit `956178e`. Music was playing when it began, and the run took the place of what played and left Music paused.
- **Play next was taken by the helper,** in under three seconds, and the track put next was the one that came when the playing track ended. **That does not show that it works.** The script had put the last track of the screen next, and did not make sure that Music was not going on to that track anyway. The Hi-Fi Mac's own trials of that evening have Play Next for a playlist's track answered `ok` with nothing put next, twice of two. The script now tries it after the plain Play, with a track above the playing one.
- **A track that ends going on to another:** twice, three different tracks in a row, with Music's repeat off.
- **Shuffle failed its check.** The playlist played within three seconds, and in the eight seconds after, with the log read every second, the helper did not say that Music's shuffle is on.
- **The plain Play, next, pause, play and back prove nothing:** the Hi-Fi Mac's own trials drove the same Music from 19:59:03.
- **20:32, the build that says how to search first was put on the phone,** asleep and with nothing tapped, and at 20:38 the build of this record, each compared with the built one.
- **20:33 and 20:39, `connects` and `search`, which play nothing: 2 of 2 each time.** A search of Apple Music for "blue" brought five songs to the first screen within seven seconds. Music stood stopped and was left so.
- **The helper changed under the first of those runs.** At 20:34:20 the connection went and came back in under two seconds, to the helper of commit `28e0ea6`, released that evening. The helper before it refused Home as `homeUnavailable`, and the new one as `homeNotAllowed`, half a second after it was asked.
- **The Apple Music list on the phone at 20:39,** in a picture: "Search Apple Music for songs or albums. Apple does not know this helper yet, so there is no Home. That is mended at Apple's developer site, and nothing is wrong at the Mac." in the colour of plain words, in four lines, under the place to type a search. At the foot, "Nothing is playing."
- **Not run on the phone since the script was mended:** every check that plays.

The library on the phone, against the real helper on the Hi-Fi Mac, on Dec 22, 2026, with Music playing there:

- **The build was put on the phone over USB,** and the pairing was kept. The file on the phone was compared with the one built.
- **Apple Music searched** for songs and for albums, **an album of two discs opened,** with its tracks numbered by disc, **the library searched,** which found nothing for the words and said so, and **the playlists listed** with their counts.
- **Two of the playlists had no tracks.** The app now lists such a playlist and does not offer it: a tap on one against the stand-in sent nothing.
- **Nothing was chosen.** That plays on the Hi-Fi, and is the owner's to do.
- **The phone's USB link dropped several times in ten minutes,** once in the second an install ended. `adb` then said the install had failed, and the phone had the new build.

The library's own lists on the phone, against the real helper, later on Dec 22:

- **The build with the lists was put on the phone over USB,** and the pairing was kept. The file on the phone was compared with the one built.
- **The owner chose a song of Apple Music from the phone,** found by a search. Pictures of the screen taken from the PC, eight seconds apart, had "Opening the album…", "Starting…", "Playing." and then the track's own line in the bar, with its line in the list marked. Now Playing had the track, its picture and its format in green. Ten minutes later the bar named a later track of the same album. It is the first choice seen made from the phone against the real helper.
- **The five lists were read,** by taps sent from the PC to lines that open and to nothing that plays: 20 artists, 23 albums, 28 songs, 8 genres and 15 composers, which is what [the helper's own run](../PLAN.md#for-m6-from-the-helper-the-librarys-lists) counted. An artist opened on its three albums, each with its year, and its other list had its four songs. An album opened on its one song, numbered 10 as the album numbers it, under the words about what plays after it. A genre opened on its albums, with its three lists to choose from. The mark at the top right had a list read again, and it came the same.
- **Now Playing came over the album** by the bar. Its mark at the top left led back to the album as it was left, and three steps back from there led to the library.
- **One genre came under a name of Music's own making,** `MZGenre.Music.SingerSongwriter`, and is listed as it came.
- **Music stopped being open on the Mac while the lists were read.** The app's log has the state without Music at 13:48:20 by the phone's clock. In the minute before it a list had been read again by the mark and the Songs list opened. The times of those taps were not kept. The Playlists list, asked for at 13:48:41, said "Music is not open on the Mac.", and so did Now Playing. At 13:51:08 Now Playing said that nothing was playing, and by 13:51:33 a track played. Nothing that plays, stops or closes was sent from the phone, and the helper has no request that closes Music. Whether the reading had a part in it cannot be told from the phone. [The plan](../PLAN.md#for-the-helper-from-the-lists-on-the-phone) asks the Mac's side to look.
- **That track played with no picture.** The helper answered "There is no picture for that." each time the app asked, ten times in its first two minutes, and the app showed its own mark in the picture's place.
- **The next three tracks in the app's log had none either.** The helper answered in the same words two, five and three times. The two tracks after those each had a picture with the first asking, in 0.6 and 0.8 seconds.
- **The owner opened a playlist,** at 13:59, and the screen was read from the PC with no tap: its name, how many tracks it has, the button, and its tracks with their artists, albums and lengths, from the real helper. Its first track was playing, marked in the list and named in the bar. Whether it was begun by the button or by the track's own line was not seen.
- **The playlist was not seen to go on.** Two minutes into its first track the owner tapped a found track on the library screen, looking for Play next, and it played.

The build with Play next, on the phone, that afternoon:

- **Put on the phone over USB at 14:52 by its clock,** at the owner's word, with the phone asleep. The file on the phone was compared with the one built, and the file that holds the pairing was still there, with its date of that morning.
- **The mark is on each song's line** of a search of Apple Music, with the phone upright and on its side.
- **The owner tapped Play next,** and the PC read the screen with no tap. The two choices were seen open, and then the song's name was in the bar with "The helper on the Mac does not have Play next yet. Nothing was changed." in the colour of a warning, for 15 seconds, and after it the playing track's own line again. It was watched so twice. The first tap of all was looked at 20 seconds late, when the words had gone.
- **The track that played went on.** The app says those words only when the helper answers that it does not know the request, so that is what the helper on the Hi-Fi Mac answered.

The build with Shuffle, on the phone, later that afternoon:

- **Put on the phone over USB at 16:06 by its clock,** at the owner's word, with the phone asleep. The file on the phone was compared with the one built, and the file that holds the pairing was still there, with its date of that morning.
- **The phone was left asleep,** and nothing was tapped from the PC, then or after.
- **The owner opened the app at 16:10 and tapped Shuffle,** on a playlist of 19 tracks. The PC read the screen 26 seconds after the last touch: the two buttons side by side, each with its words on one line, and the bar at the foot with the track that played and no words of a choice. The words stay a quarter of a minute, and had gone.
- **Nothing was changed at the Mac.** The app's log had no `play` event, and the track that played went on. What the app said of it was not seen. A debug build keeps what it says of a choice in its log since then.
- **That build was put on the phone at 16:23 by its clock,** at the owner's word. The file on the phone was compared with the one built, and the pairing was kept. The app was open on Now Playing, and the install closed it.
- **The owner tapped Shuffle again at 16:25,** with the phone on its side. The log has the request sent and the helper's answer 31 milliseconds later, `badRequest` with "The helper does not know the request "playShuffled".", and then the app's words: "The helper on the Mac does not have Shuffle yet. Nothing was changed.", as a warning. A picture of the screen taken from the PC 12 seconds after the tap has them in the bar, in the colour of a warning.
- **The last line of them was below the edge of the screen.** On its side the two buttons were one under the other, and the playlist's name took two lines. They are on one row now, and the side brings the bar into sight when it has something to say of a choice.
- **The build with that was put on the phone at 17:01 by its clock,** at the owner's word. It also names the example requests the helper's half added, reads `music.shuffle`, and says in its log how that stands. The file on the phone was compared with the one built, and the pairing was kept. The app was open on Now Playing, and the install closed it.
- **The owner opened the app again at 17:02,** and it connected in three seconds with the pairing it kept, to the helper that is on the Hi-Fi Mac since 16:51. The first state it was sent said that Music's shuffle was on. By the Mac's record it was off when that helper started. What turned it on is not known here: the phone's log reached back three minutes, and had nothing of the app from before 17:02.
- **At 17:06 a state came with no track and without `music.shuffle`,** with Music running, allowed and stopped, which is what the helper sends while Music does not answer it. The phone slept 13 seconds later. [The plan](../PLAN.md#shuffle-for-a-playlist) has the rest.
- **What the owner heard at the Hi-Fi that evening,** with a playlist shuffled from the phone: it begins at a track of Music's choosing, a track that plays to its end is played again, and a skip forward goes to another. The app was not connected when most tracks ended: the phone sleeps a minute after the last touch, and its log has the app connected for under two minutes between 17:02 and 17:06 and not once from 17:07 until it was read at 17:26. By their source neither the app nor the helper sends Music anything when a track ends, and the helper never sets Music's repeat. What played the track again was read at the Hi-Fi Mac the next morning: Music's repeat is One. [The plan](../PLAN.md#shuffle-for-a-playlist) has it.

On the phone against the helper on the Hi-Fi Mac, at 19:07 on Dec 23, 2026. The owner had opened the app, and at their word Settings and the Apple Music list were opened from the PC, with nothing tapped that plays:

- **Settings said which helper it is:** "Helper's version" 0.2.0 and "Helper's commit" `9c13aab`, which is the helper released at 18:56 that day. The app's log had the same at the connection.
- **The Apple Music list said why there is no Home.** Home was asked for at 19:08:21 and refused half a second later, `homeUnavailable`: "Apple does not know this helper yet. Whoever released it mends that at Apple's developer site, not at the Mac." It was in three lines under the search field, in the colour of a warning.
- **The helper said that Music's shuffle and repeat are off,** by the app's log.
- **The connection was lost for five seconds at 19:08:41** and was found again by itself. The phone's Wi-Fi mark was gone from its status bar in the picture taken then, and the list said "The helper cannot be reached. Looking for it…" over the helper's words for Home, which stayed.
- **No fault of the app's in the phone's log.**

The marks for shuffle and repeat, the bar's marks, the ground's colour, the sweep and the lists along the foot, on the emulator of Android 6 against the stand-in, on Dec 24, 2026:

- **A tap on the mark for shuffle** sent the request, the stand-in logged "Music's shuffle was turned on.", and the mark took the accent colour when the state said so. A second tap turned it off.
- **Three taps on the mark for repeat** set everything, then the one track, where the mark has a 1 in it, then off.
- **A sweep to the left on the picture** was logged as "A handset asked for next.", and one to the right as "A handset asked for previous." A slow short drag and a move downward sent nothing.
- **The bar's marks:** a pause, a next and a play were each logged by the stand-in, and the bar had the playing track's picture.
- **The ground took a colour from each picture,** in both looks, and the system's bar with it.
- **The three lists along the foot** each opened its list. With the phone on its side Now Playing had the two marks under the track's names, and the bar had the mark for play or pause alone.
- **The app's mark,** four bars that step down to a dot, was on the emulator's launcher.
- **[The script](#tried-by-a-script) passed, 13 checks of 13,** with this build.

Artists, the library searched in groups, and the letters, on the emulator of Android 6 against the stand-in, on Dec 24, 2026:

- **An artist was found in a search of Apple Music** and opened on its two albums, and an album opened from there with its tracks. The stand-in logged the search, the artist listed and the album.
- **"More by this artist"** on that album led to the artists of that name, which was one line.
- **The library, searched for a word,** showed an album under "Albums" and six songs under "Songs". Searched for an artist's name, it showed the artist under "Artists" over that artist's songs. The album found opened on its songs.
- **Letters down the edge of a list of 745 songs,** 18 of them from A to Z, with the phone upright and on its side. Upright, a touch low on the edge brought the list to the T's, and the lines before them came when the list was drawn back down. A touch on the first letter brought the top, and one on the last the Z's.
- **With the stand-in as a helper built before these,** the list had no letters and its whole width, the library's search showed its songs with no group named, and artists in Apple Music read "The helper on the Mac does not find artists yet. It finds songs and albums.", in the colour of plain words.
- **[The script](#tried-by-a-script) passed, 14 checks of 14,** with its new check for artists.

On the phone against the helper on the Hi-Fi Mac, from 12:19 to 12:20 on Dec 24, 2026, by [the script](#tried-by-a-script) with its three checks that play nothing, at the owner's word. The phone had the build of 12:15, and the helper was 0.3.0:

- **It connected,** and Settings had the helper's version, 0.3.0, and its commit, `b29e0c9`.
- **A search of Apple Music for a word brought songs** to the first screen within 6 s. Before it the list said how to search, in plain words: the helper gave no Home, as `homeNotAllowed`.
- **Artists by the same word came within 2 s,** five on the first screen, and the first opened on 26 albums. It is the first time a handset asked the helper for artists, and for an artist's albums.
- **Nothing was chosen and nothing played.** By the helper's state, Music was at the end as it was found.
- **No fault of the app's in its log.** Its only refusals were of Home.

On the phone against the helper on the Hi-Fi Mac, between 12:21 and 13:07 on Dec 24, 2026, read from the app's log after the owner said that the picture did not match the track, and again after the owner said that it goes with Play next:

- **The picture was another album's than the track's,** by a picture of the phone's screen at 12:23, which is not kept here. The track was `track-4847`, which had been put next from Apple Music.
- **The helper gave that picture for that track every time:** the same 103,262 bytes at thirteen askings, twelve of them between 12:21 and 12:26 over three connections, and one at 13:05, when the track played again. The tracks between had pictures of their own, of other sizes.
- **The track put next while it played got another picture, and by the owner's eyes it was the cover of the album `track-4847` is from.** Play next was sent at 13:05:36 and accepted two seconds later. The track began at 13:06:25 as `track-5572`, and the helper gave 78,281 bytes for it at three askings. Those bytes are nowhere else in the app's logs that were kept that day. The phone's screen was not seen for it: the phone was asleep when it was looked at.
- **So the picture goes with Play next, which is the owner's reading, and it is one carried over.** This page said at first that it was not, since the tracks played before had other pictures. That was wrong. The picture is carried from what played as the track was put in, and that is another picture than the app was given for that track.
- **The session on the Hi-Fi Mac read it at the Mac the same day,** and its comments on pull request 2 have the record. In three Play nexts, a track put in from Apple Music got, from Music, the cover of the album that was playing as it was put in, and kept it when it was put in again. Music has both tracks as `URL track`. The picture Music gives for `track-4847` was looked at there, and the catalog's own picture for its album, which is the right one.
- **The app showed what it was given.** It declines the picture it last showed for another album, and neither of these was that picture.
- **Mended the same day on the helper's side.** Helper 0.3.1 gives a track of the catalog its album's cover from Apple, and does not ask Music for it. [The plan](../PLAN.md#a-cover-that-was-another-tracks-and-where-the-helper-gets-covers-now) has how it was found and what the helper does.
- **Seen from the phone at 13:49, in the app's log:** the helper said 0.3.1, and for `track-5572` it gave 87,089 bytes at four askings, where it had given 78,281 at 13:06. The track had been put next again at 13:47, by Music's log as the session on the Hi-Fi Mac read it. That session read the same 87,089 bytes at the Mac and looked at them: the cover of the track's own album. The owner told that session that Play next shows the right cover now. On a new connection the answer came 0.7 s after the connection was made, with the track nearly two minutes in.
- **Not seen from here:** the phone's screen, which was asleep a minute later, and the picture of a track in its first seconds.
- **The app's log says of each track whether the state has it from the catalog,** since the build put on the phone at 13:49 that day, at the owner's word, with the phone asleep as it began and nothing tapped. Its first such line there was for `track-5572`: "from the catalog".
- **Not known:** why the picture did not change with the track on Dec 22, further up, for two tracks streamed from the catalog before the app had Play next. In the development Mac's trial a track chosen by itself had its own cover from Music.

On the emulator of Android 6 against the stand-in, on Dec 24, 2026, with the build that knows its own commit:

- **Settings, under the app's version:** "App's commit" and the seven characters of the commit the build was made from.
- **The app's log** had the app's version and that commit at the connection, before the helper's.
- **A build of work not yet committed** wrote the commit before it and that files had changed since. That was read in the file the build makes, and was not looked at on a screen.
- **On the phone since 14:12 that day,** at the owner's word, over USB with nothing tapped. The phone was awake on its launcher as the install began. The installed file has the checksum of the built one, which is of commit `12c5fa6`. At 14:13 the owner had the app open, and its log said at the connection that the app is 0.1.0 (1), built from `12c5fa6`, and that the helper is 0.3.1. Its Settings has not been read there yet.
- **The install left "Google Play Store has stopped" on the phone's screen.** Each install over USB makes the store stop on that phone, by a fault of its own, and with the phone awake Android says so. It is not the app's, and the app is not in it.

On the emulator of Android 6 against the stand-in, on Dec 24, 2026, at 14:42, with the covers in the lists:

- **Songs found in Apple Music** each had their album's cover at the left of the line. Five lines of one album were served by one asking: 4,349 bytes, 16 ms after it was sent.
- **Albums found:** four lines, two with their covers, each asked for once. The album that names no cover had a plain square and was not asked for. The one the stand-in has no picture for had a plain square too: the app's log has the helper's refusal, "There is no picture for that.", once, and no second asking for it on that connection.
- **An album opened** had its cover beside its title, asked for at 300 pixels, 6,815 bytes, and its tracks had none. With the emulator on its side the cover was smaller, in the size of a line's, and nothing was asked.
- **An artist found** had no picture and no place for one. The albums of the artist had their covers, from what was kept, with nothing asked.
- **As a helper from before the covers,** the stand-in named none, and the albums found were listed as before, with no place for a picture.
- **After the app was stopped and started,** the same four albums had their covers from the files, and the one asking in the log was for the cover that had been refused. The cache folder had four files then, three covers in the size of a line and one at 300.
- **Not seen:** a list long enough to be drawn past many covers at once. The stand-in's catalog is five albums, so the pace of the askings is shown by the tests alone. Nor anything of it on the phone or from the real helper.

On the emulator of Android 6 against the stand-in, on Dec 24, 2026, at 14:55, with the star:

- **A tap on the picture** put the star where the transport was, drawn empty, with "Not a favorite" under it. Nothing else on the screen moved. Another tap brought the transport back.
- **A tap on the star** was answered in 20 ms, and the star was filled, with "Favorite" under it, when the state said so, some 150 ms after the tap. The stand-in's log had the mark. A second tap took it off the same way.
- **A track the stand-in's Music went on to** had its own star, filled, as that track is a favorite there. A mark taken off at the stand-in, as at the Mac, emptied the star.
- **With a Music that does not say,** the star went, and the words came in its place.
- **With the emulator on its side** the star stayed in the transport's place, and a tap on the picture brought the transport back. After the app was left and come back to, the transport was there.
- **Read out:** the picture says what a tap on it does, and the star how it stands and what a tap asks. Nobody has listened to it.
- **Not seen on a screen:** a tap that arrives after Music has gone on. The tests have it over a connection, with a helper built before the star, a Music that cannot be asked, and no track.
- **Not seen at all:** the real helper. The helper's half is in the development Mac's pull request 7, and is not merged or released. No mark has been set in a real Music.

On the phone against the helper on the Hi-Fi Mac, on Dec 24, 2026, at 15:04, after the owner searched Apple Music there:

- **Ten covers were asked for and ten came,** by the app's log: five at 15:04:48 and five at 15:04:52, each at the size of a line. They were of 11,035 to 27,138 bytes. None was refused, and none went unanswered.
- **Each came 173 to 426 ms after it was asked for.** Of each five, three were answered after 301 to 426 ms and the two that waited their turn after 173 to 232 ms, as the rule sends three at a time.
- **Each was made into a picture.** The app's cache on the phone had ten files a minute later, and a cover is kept only once it is one.
- **Not seen: the list on the screen.** When the phone was looked at, at 15:05, the owner was on Now Playing. So that a cover stood beside its line is the owner's to say, and is not read from here.
- **Not known:** what was asked before 15:04:48, where the phone's log then began.
- **The star's line in the log:** the helper does not say whether the track is a favorite, as a helper before the star does not.

On the phone against the helper on the Hi-Fi Mac, on Dec 24, 2026, at 15:10, after the owner said that a track put next had not brought its cover:

- **The screen, read at 15:10:51 with nothing tapped:** a track 47 seconds in, with the cover of the album whose track had played before it. A picture of the screen taken at 15:05 has that cover with that earlier track.
- **The app's log had rolled to one line:** at 15:09:59, `track-5779`, the third asking, 41,256 bytes, the picture already on show. So the helper gave that picture for the track each time, and the app held no old one.
- **The track before, `track-1503`, had come as 43,053 bytes.** One cover in two files, which is why the rule that declines the picture last shown let it through.
- **The cause, as the session on the Hi-Fi Mac read it** from Music's log and the helper's, in its comment on pull request 8: the track was put next at 15:05:49, under helper 0.3.2. Helper 0.3.3 was installed there from 15:07:01 to 15:07:04, which starts the helper again, and the helper keeps the albums it looked up in memory alone. The track began at 15:09:40. The helper asked Music for its picture and was given the cover of what had played at 15:05:49. At 15:15 that session had the helper look the album up again, and the helper then gave the track's own cover, 141,594 bytes.
- **Met on the app's side the same afternoon,** as [the track's picture](#the-tracks-picture) has it: a track chosen on the handset is asked about by its line's cover. That build is on the phone since 15:45 that day. What the helper does at a start is the development Mac's to decide.
- **Not known:** whether the track after it, of the same album, had the wrong cover for a moment. The app shows the picture last shown for a track of the same album at once, and replaces it when the helper's answer is another.

On the emulator of Android 6 against the stand-in, on Dec 24, 2026, at 15:25, with a Music that carries a picture to a track put next:

- **A song found in Apple Music was put next while a track of another album played,** and the stand-in's Music went on to it. Now Playing had the cover of the song's own album. The app's log has the track's own name and the line's cover it was asked about by: 16,965 bytes at the first asking, 22 ms after the track came. The stand-in's log has that cover asked for at 600 pixels. Asked by the track's name it gives the picture of the track before, and a test over a connection has that.
- **After the app was stopped and started in the middle of that track,** the picture was asked for by the line's cover again and came 36 ms after the connection. The file in the app's cache had the song.
- **A track nobody chose on the handset,** which the stand-in was sent back to, was asked about by its own name as before.
- **An album played from its top** had its five tracks kept, each with the album's cover. Its second track had the picture at once, as a track of the album last shown, and was asked about by the cover's name.
- **Not seen:** the phone, and the real helper. A track that Music has in other words than its line had is asked about by its own name, and whether Music words any track so is not known.

On the phone against the helper on the Hi-Fi Mac, on Dec 24, 2026, at 15:48, after the owner put a song next there with the build that asks by its line's cover:

- **Play next was sent at 15:47:28 and accepted 2.7 seconds later,** by the app's log, for a song found in Apple Music. Five covers of the list had come three seconds before, each within half a second. The file in the app's cache had one song then.
- **The track began at 15:48:29 as `track-5859`,** which the state has from the catalog. The app's log has it asked about by its line's cover: 99,491 bytes at the first asking, 319 ms after the track came, and shown. The second asking brought the same.
- **The screen, read at 15:48:36 with nothing tapped:** the track five seconds in, with the cover of its own album, as a picture of the screen taken from the PC has it. The track before it was of another album and had another cover, in a picture taken fifteen seconds earlier. The owner said the same a minute later: the picture changed with the track.
- **The star's line:** the helper said of this track of the catalog that it is not a favorite.
- **What this does not show:** the helper was not started again between the Play next and the track. It had looked the album up to put the track next, so it may have given the right cover by the track's name too. The start in between is what brought the wrong cover at 15:10, and that has met the stand-in alone.

The star, in the app's log on the phone against the helper on the Hi-Fi Mac, on Dec 24, 2026, at 15:48, read that evening:

- **The owner tapped the star for the track that had been put next,** `track-5859`, a track of the catalog. The log has three requests for on, at 15:48:47.8, 15:48:50.0 and 15:48:52.3, each answered that Music took it, after 502, 309 and 301 ms.
- **The state said the mark at 15:48:52.8,** five seconds after the first tap. By Music's own log at the Hi-Fi Mac, as its session has it on pull request 11, Music first added the track to the library, and made two edits for the one track.
- **So the star works from the phone against the real helper,** for a track of the catalog, and a star on such a track adds it to the library.
- **And the app was at fault.** The star was open again at each answer, empty, for the four seconds until the state said the mark, and was tapped again. Nothing was tapped from the PC.

On the emulator of Android 6 against the stand-in, on Dec 24, 2026, from 18:03 to 18:06, with Add to playlist and with the star that waits for the state:

- **A tap on the picture brought the star and Add to playlist side by side,** each with its words under it.
- **A tap on Add to playlist listed six playlists** under the playing track's title, each by its name with its count of tracks under it. The seventh, which the stand-in's Music fills by a rule, was not among them.
- **A tap on one added the track.** The app said "Added to" and the playlist's name at the top, in plain letters. The stand-in's log has the track added and the playlist one track longer, and the list opened again had the new count. The app's log has the picture's name and the count of tracks, and no name of a track or a playlist.
- **The same playlist chosen again** was refused in the helper's words: "The track is in that playlist already. Nothing was added."
- **With the stand-in's Music slow to mark,** as Music was for a track of the catalog, three taps on the star within three seconds sent one request. The star had "Asking Music…" under it and stayed closed for the four and a half seconds until the state said the mark, and was filled then.
- **As a helper built before Add to playlist,** the function had no mark, and in its place the words "The helper on the Mac names no playlist that takes a track." The star beside it was as before.
- **With the list open, the stand-in's Music went on to the next track,** and the list went.
- **Not seen:** the phone, and a real helper. A list of more playlists than the screen holds. The phone on its side. The development Mac's helper had added tracks to a playlist of a real Music from 17:51 that evening, through its own tool, which the PC read later that evening. No handset has asked a real helper.

On the emulator of Android 6 against the stand-in, on Dec 24, 2026, from 18:17 to 18:28, with the check for updates and with a track from outside the library:

- **Settings had a group "Updates"** under the helper's and the app's: "Helper", "App" and "The Mac last looked", and under them a button, "Look for updates now".
- **With nothing newer released:** "The helper on the Mac is 0.2.0 stand-in, built from 0a1b2c3. No newer one is released." and "No app is released."
- **With a newer helper and an app released,** both made up by the stand-in: "A newer helper is released: 0.3.4 (build 220), built from bbbbbbb, of Dec 24, 2026. The one on the Mac is 0.2.0 stand-in, built from 0a1b2c3." and "A newer app is released: 0.2.0 (build 12), built from 1234abc, of Dec 24, 2026. This one is 0.1.0."
- **With the check turned off at the Mac,** the group had one line, "Check for updates", with the helper's words: "The check for updates is turned off at the Mac." The same with the place not answering and with it asked too often, each in the helper's words.
- **What was found before stayed on show** when the releases could not be looked at again, with the helper's words under it.
- **As a helper built before the check,** Settings had no such group and no button. Told to be one that has it, and Settings opened again, the group was back.
- **A track from outside the stand-in's library was added to a playlist.** The function was closed, with "Asking Music…" under it, for the five seconds the stand-in's Music took to have the track in the library. Then the app said "Added to" the playlist's name "and to the library." in plain letters. The app's log has "added, and to the library, after 5008 ms".
- **With the stand-in's Music late with the library,** the helper's refusal came after its twelve seconds, and the app, still waiting, said it as a warning in the helper's words: "Music was asked to put the track in the library, and it was not there after 12 seconds. Nothing was added to the playlist. Asking again adds it once Music has it."
- **Not seen:** the phone, and a real helper. Settings with the phone on its side. A released app held against this one by a real helper, since no app is released. The same version built from another commit, which the tests have and the stand-in does not make.

264 tests pass: 201 of the protocol, the session, the words and the rules for a search, a choice, a track to play next, a playlist shuffled, a list in pages and by its letters, Home, the picture, the colour taken from it, the covers of a list, the covers of what was chosen, the star's wait for the state, Add to playlist and what is released, 58 over a real encrypted connection, 5 that read a drawn QR code from a camera frame. The first 201 read every example reply of the helper's, the eight of Add to playlist and of the check for updates among them, and write every example request, which since that evening has `addToPlaylist`, `updates` and `updatesFresh`. The helper's own check, which needs a Mac, was run on the app's branch at `72bdf95` by the session on the Hi-Fi Mac, from 18:33 to 18:37 that evening. It ended with 0, with 340 tests, and the helper's test read each of the 47 example requests. Two of the five draw the code at slants: one at every slant of the trial, and one at slants that ZXing alone is shown not to read.

Not tried yet:

- **Add to playlist, on the phone and against a helper that has it.** The app's half was built on the evening of Dec 24, 2026 and has met the stand-in alone. The helper's half is in `main` since 18:05 that evening, and the helper with it, 0.3.4, is released since 20:04. It is the Hi-Fi Mac's to install. That Mac tried it against a real Music from 17:51, through its own tool: a track of the library was added in about a second, and a track of Apple Music that was not in the library in 6.4 seconds, by way of the library. No handset has asked. The build with it is on the phone since 20:03:25 on Dec 24, 2026, put there at the owner's word over USB, with the phone asleep and nothing tapped. The installed file has the checksum of the built one, which is of commit `72bdf95`. Nothing has been looked at there. With helper 0.3.3, which the Hi-Fi Mac had when the build went on the phone, it would show no mark for the function, and the words that the helper names no playlist that takes a track.
- **The check for updates, on the phone and against a helper that has it.** The app's half was built the same evening and has met the stand-in alone. The helper's half is in `main` since 18:05, and in helper 0.3.4, released at 20:04 and the Hi-Fi Mac's to install. The build with it is on the phone since 20:03:25 that evening, as above, and Settings has not been opened there. With helper 0.3.3, which does not know the request, Settings has no "Updates". No app is released, so the app's own line has nothing real to hold itself against until one is, and none is until the owner says so.
- **The star that waits for the state, on the phone.** It has met the stand-in alone. The build with it is on the phone since 20:03:25 on Dec 24, 2026, as above, and it needs no newer helper than the 0.3.3 on the Hi-Fi Mac. The star has not been seen there with it. A tap on it marks a track in the owner's library, and is the owner's to make.
- **A track put next from the phone, with the build that asks by its line's cover.** That build had met the stand-in alone. It is on the phone since 15:45:25 on Dec 24, 2026, put there at the owner's word over USB with nothing tapped. The installed file has the checksum of the built one, which is of commit `baf0da5`. The phone was asleep when it was looked at, at 15:45:06, and the owner woke it and opened the app within that second, so the install closed the app under the owner's hands. The owner had it open again at 15:45:59, and its log said at the connection that it is built from `baf0da5` and that the helper is 0.3.3. The track that played then was one the state has as not from the catalog, and was asked about by its own name, as such a track is. With this build the wrong cover of 15:10 should not come for a track chosen on the handset, also when the helper is started again before the track plays. **Seen since, at 15:48 that day:** the owner put a song next there, and it came up with its own album's cover, asked for by its line's cover, as above. Not seen on the phone: a track put next and the helper started again before it plays.
- **The star, on the phone and against a helper that has it.** The build with it is on the phone since 15:01 on Dec 24, 2026, with the covers. The helper with the star, 0.3.3, is on the Hi-Fi Mac since 15:07 that day, by its session's word. So a tap on the picture there now shows a star, and a tap on the star marks the track that plays in the owner's library. Neither has been seen: at 15:05, under helper 0.3.2, the phone's log said that the helper does not say whether the track is a favorite. **Read since, at 15:16 that day, in the app's log on the phone:** the helper said that it is 0.3.3, and of the track that played, one that the state has as not from the catalog, that it is a favorite. So the app has the star's standing from the real helper. The log has no tap on the star, and the screen was not looked at. **Tapped since, by the owner at 15:48 that day,** for a track of the catalog: the helper took it and the state said the mark five seconds later, as the record above has it. The development Mac set a mark and took it back in a real Music at 15:02, for a track of the library, through its own tool. Not known: how long the star takes to fill on the phone, whether Music takes the mark for a track of the catalog that is not in the library, and what Music then does with such a track, which is the owner's to try.
- **The covers in the lists, on the phone and from the real helper.** The helper on the Hi-Fi Mac names them since 14:25 on Dec 24, 2026. The app that asks for them has met the stand-in alone. It is on the phone since 15:01 that day, put there at the owner's word over USB, with the phone asleep and nothing tapped. The installed file has the checksum of the built one, which is of commit `a84b2f2`. At 15:04 the owner searched Apple Music there and ten covers came, each within half a second, as above. Not known: how a long list of results feels while they come, what a search costs of the helper's forty requests in two seconds on a phone that is typed on quickly, and an opened album's cover.
- **More choices from the phone:** an album, a track of it, a playlist left to go on to its next track, a track of a playlist other than its first, and a song of the library. The owner has chosen songs found by a search, and begun a playlist.
- **Play next against a helper that has it.** The helper on the Hi-Fi Mac has it since the evening of Dec 22, and needs a permission at that Mac before it takes a track. On the phone the choice has met the helper that was there before, which did not know it. On Dec 23 at 19:58 the script put a track next from the phone and the helper took it. The track came next, and may have come anyway, so that run does not show it. **Seen since,** on Dec 24 at 09:43: the owner put a track next from the phone, and Music's log at the Hi-Fi Mac has one item put after the playing one. Which kind of track it was is not known.
- **Shuffle against a helper that has it,** seen from the PC. The helper on the Hi-Fi Mac has it since the evening of Dec 22. On the phone the owner tapped it against the helper that was there before, and the app said that the helper does not have it yet. The owner has since heard a playlist shuffled at the Hi-Fi, and a track played again at its end. The script shuffled a playlist from the phone on Dec 23 at 19:56: it played, and the helper did not say within eight seconds that Music's shuffle is on. Why is for the helper's log to say.
- **Music's repeat, on the phone.** What played a track again at its end was Music's repeat, read as One at the Hi-Fi Mac on Dec 23. The helper says it in the state since that day, and ends a repeat of one track at a choice. The app reads it and writes it to its log, and until Dec 24 no screen showed it or turned it off. Now Playing has a mark for it since that day, which the phone has since 12:15 on Dec 24. At 19:07 on Dec 23 the helper on the Hi-Fi Mac told the phone that Music's repeat is off. A repeat of one track ended by a choice from the phone has not been seen.
- **Home against a helper that Apple answers.** The helper on the Hi-Fi Mac has Home since Dec 23, and Apple did not know that helper that evening and gave it none. The app has read the helper's examples and run against the stand-in. What Apple Music gives for a real account has not been seen.
- **Home on the phone.** The build with Home is on the phone since 17:28 on Dec 23, 2026, put there at the owner's word with the phone asleep and nothing tapped. The package on the phone was compared with the built one, and they are the same. The owner opened the app at 17:54 and its library at 18:01:39, for under a minute, by the phone's record of its screens. The helper on the Hi-Fi Mac was by then one with Home, built there at 17:39, with Home off. What the phone showed was not read: its log had rolled before it was looked at, and the phone was asleep. At 18:36 the build that reads Music's repeat and waits 23 seconds for Home was put there the same way. The owner had that one in front at 18:48 and at 18:51, on Now Playing and not in the library, by the phone's record of its screens. The helper its developer released was on the Hi-Fi Mac since 18:07. Whether the app reached it then was not read: the phone's log had rolled by 19:03, with the phone asleep. Since 19:04 the phone has the build that shows the helper's commit, put there the same way and compared the same way. At 19:08 its Apple Music list was read against the helper released at 18:56, and Apple had given that helper no Home, as above. So the phone has shown no Home yet.
- **A playlist left to go on to its next track against the real helper,** watched from the phone. Against the stand-in the app follows it and asks for nothing. **Seen since,** by the script on Dec 23 at 19:57: two tracks sent near their end each went on to another, with Music's repeat off.
- **The bar wholly in sight on the phone held on its side.** The build with it is on the phone, and has not been looked at there with words of a choice in the bar.
- **The tracks Music goes past, against a helper that marks them, and on the phone.** The app marks them since Dec 24, 2026. On the emulator of Android 6 against the stand-in that day, the two such lines of its sixth playlist were dimmed, each with its words, a tap on the one with no file sent nothing, a tap on the one not ticked played it, and the playlist played from its top began at its first track. That build is on the phone since 10:06 on Dec 24, put there at the owner's word with the phone asleep and nothing tapped. The helper that marks tracks is on the Hi-Fi Mac since 10:25 that day. The phone has not been looked at with the two together.
- **The marks for shuffle and repeat against the real helper.** Now Playing has them since Dec 24, 2026, and they have met the stand-in alone. The phone has them since 12:15 that day, and what a tap on either does there has not been read. The helper has taken `shuffle` and `repeat` from its own trials and from no handset. What Music does when shuffle is turned on while an album or a single track plays is not known.
- **The new bar, the ground's colour, the sweep and the lists along the foot, on the phone.** They were seen on the emulator of Android 6. The phone has them since 12:15 on Dec 24, 2026, and has not been looked at with them.
- **The library searched in groups, and the letters, on the phone and against the real helper.** The helper has them since Dec 24, 2026. The phone has the build with them since 12:15 that day, put there at the owner's word over USB with nothing tapped. The package on the phone was compared with the built one, and they are the same. Artists in Apple Music were seen there at 12:20, as above. The library's search and a list with its letters were not asked for in that run.
- **An album opened from an artist's albums, and "More by this artist", on the phone.** The script opens an artist and goes back. A touch on a letter with the phone on its side was not tried either, nor the letters with the screen read out.
- **The ground's colour on Android 17,** where the app is drawn under the system's bars.
- **A search of the library that finds something,** the phone's own keyboard over the list, and the library with the phone on its side, on the phone.
- **Typing as a person types,** and what an evening's searching costs of the twenty searches a minute the helper allows.
- **On the phone:** the transport tapped with the helper reached over Wi-Fi. Over Wi-Fi the phone has paired and shown what plays, and the taps were seen through the cable.
- **Against the real helper:** pause, next, back and a new position, each watched from the phone to the Mac; the notices; each piece away; and the helper stopped and found again. The owner tapped play and the Mac played. Nothing else of the transport was watched. The script tapped next, pause, play and back on Dec 23 at 20:00, while the Hi-Fi Mac's own trials drove the same Music, so what it saw of them proves nothing.
- **The picture's rule declining a picture, on the phone.** It is tested. On the phone, since it was written, the stale picture has come only as the first after the app started, which the rule cannot tell. Nor has a track gone from the state and come back within one connection since the app began to ask less.
- **The typed code with the real helper.** The phone paired with it by the QR code. The typed code with the check number has met the stand-in only, on emulators.
- **A code read with the phone on its side.** The scanner's arrangement for that was seen on the phone with the camera's picture in it. Nobody noted how the phone was held for the pairing after it.
- **The QR code with glare, in poor light or from far off** on a phone. How near the phone has to be was measured on the emulator alone.
- **Bonjour:** finding the helper again at a new address. The phone has found it for the pairing screen's list.
- **Hours of use, sleep and wake, Wi-Fi lost and back** on a phone. The reconnecting is tested with a clock the tests move.
- **TalkBack.** Every control has its words, and nobody has listened to them. A line of a list is read as one thing, and the track Music has is said to be playing.

## Open

- **A typed code rests on six digits twice.** The check number is worked out from the first eight hex digits of the certificate's fingerprint, and Bonjour announces sixteen. Somebody on the home network who relays the code to the real helper could make a certificate with the same check number in little time. The QR code is not open to this, because it carries the whole fingerprint. Until the protocol gives the typed code more to compare, the QR code is the pairing to prefer.
- **`otherRateSwitcher` names no program,** so the app can only say that there is one.
- **A track of Apple Music that the helper did not look up can still come with another track's cover.** Since helper 0.3.1 a track chosen or put next from a handset has its cover from Apple. One started at the Mac itself, or one that plays after the helper was started again, has Music's picture, and for a track that was put next Music gives the cover of what played as it was put in. The app shows such a picture unless it is the one it showed last. Since Dec 24, 2026 the app asks about a track that was chosen on this handset from a line of Apple Music by that line's cover, and so has the right one for it whatever the helper looked up. That leaves a track started at the Mac itself, one that another handset chose, and one that Music has in other words than its line had. [The plan](../PLAN.md#a-cover-that-was-another-tracks-and-where-the-helper-gets-covers-now) has what is not covered.
