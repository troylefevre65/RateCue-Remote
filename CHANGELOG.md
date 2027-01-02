# Changelog

What changed in RateCue Remote, release by release. Its three pieces are released apart: the helper on the Mac, the app for Android, and the app for iPhone, iPad and Apple TV. All three are development previews.

Each line says what a listener notices, and the number after it is the pull request that has the rest. Tests, records and pages are left out. The first public release was helper 0.3.0, on Dec 24, 2026, and [the plan](PLAN.md) has what came before it. Since features were locked on Dec 28, 2026, a release that only mends counts the last figure up, as [the beta's page](BETA.md#from-the-lock-to-the-beta) says.

## The helper

### 0.4.3, Jan 1, 2027

Mends alone, for the first beta.

- **A song is put next while the Mac's display is asleep.** The helper refused each one with "The track did not come up in Music's window.", and the music played on. It now has macOS turn the display on first, so a display that is connected lights up at each Play Next ([#307]).
- **The question before a song put next comes in the first moment of a station's track, too.** As such a track began, the remotes could be told of full level for up to 2.3 seconds, and only then of the level that Music turns it down to. A song put next just then could make the music louder with nobody asked. For the track's first three seconds the remotes are now told of no level, and ask ([#306]).

### 0.4.2, Dec 31, 2026

Mends alone, for the first beta.

- **The question before a song put next comes for a station that began late, too.** Where something else had been tapped before Music began it, the helper did not take it for a station. Without RateCue's level of the track, a song put next could then make the music louder with nobody asked ([#255]).
- **Music that a remote starts on a Mac that slept is to be heard.** The remote said that it played, and nothing was heard until the Mac was woken fully. The helper now tells macOS that a user is active, once a remote starts music after a sleep. That turns the Mac's screen on ([#275]).
- **A station that is tapped again as it begins counts as one choice.** The helper waited for yet another track, and for 15 seconds every remote went on saying what it said before, such as "Nothing is playing", with the music on. While it does have to wait for a station, it tells the remotes every second what plays ([#259]).

### 0.4.1, Dec 29, 2026

- **A remote has the music where it is.** Every remote was behind it by a tenth of a second and more, and as far behind all through a song. A position bar does not show that, and lyrics that go by with the music lit up late ([#240]).

### 0.4.0, Dec 29, 2026

Mends alone, for the first beta.

- **A move of the position's bar that was meant for the track before no longer moves the next one.** The helper refuses it, and the remote says so ([#224]).
- **The helper's command takes only the words it knows.** It passed over a word it did not know, and ran: `setup --help` set the helper up. `Packaging/uninstall.sh --dry-run` removed the helper, and now says what it would remove and removes nothing ([#223]).
- **The setup leaves Apple Music's Home off,** since Apple does not know this helper yet and gives it none. macOS asks nobody about Apple Music any more ([#220]).
- **The helper's log has no names in it.** A report of a fault asks for that log ([#192]).

### 0.3.19, Dec 28, 2026

- **Lyrics, from LRCLIB,** for a remote whose listener has said yes to it. The helper sends the title, artist, album and length of the track that plays, and nothing else of the track. It says which program asks, as LRCLIB requires ([#151]).
- **An add to a playlist is sure or refused.** Only the track that plays is added, and where Music does not say whether the playlist has it, the helper says so ([#172], [#178]).
- **Nothing is changed late.** The five seconds that a tap has include the lookup at Apple's search ([#167]).
- **The helper's requests to Apple and to GitHub name neither the Mac's languages nor its system** ([#174]).
- `remotectl` takes what it is given, or refuses and asks nothing. The setup says apart what is installed, what can be paired and what is optional ([#165], [#166]).
- A move of a second along the track is told to the remotes, and the log says when somebody was refused ([#150], [#153]).

### 0.3.18, Dec 27, 2026

- **How loud a track was mastered** goes to the remotes, by what RateCue reads ([#129]).
- **A remote can ask before a song put next makes the music louder.** The helper says when it would ([#137], [#142]).

### 0.3.17, Dec 27, 2026

- **Twelve digits to pair by,** which name the helper too ([#124]).
- **A track that Music does not play** is told to the remotes, and a tap goes past it ([#125]).
- **After an error of Music's own the helper has it go on** to the next track by itself, with no remote connected as well ([#127]).
- What pairs with the helper is called a remote, and not a handset ([#122]).

### 0.3.16, Dec 27, 2026

- The cover of a track from the cloud library comes by its album's number ([#113]).
- Two looks that could miss a program which was running, RateCue in the one and Music in the other, no longer do ([#116], [#118]).

### 0.3.15, Dec 26, 2026

- **Whether the DAC has the track's format,** in RateCue's words ([#109]).
- A pause between two tracks is told only when it lasts ([#108]).

### 0.3.14, Dec 26, 2026

- **A search gives the original of a song,** which Apple's public search leaves out where it is marked explicit ([#96]).
- **The level that Music gives a track** goes to the remotes ([#100]).
- Play Next takes a clean and an explicit track ([#94]).
- Every line of Up Next has a cover ([#98]).

### 0.3.13, Dec 26, 2026

- **A remote can have Music opened on the Mac** ([#87], [#88]).

### 0.3.12, Dec 26, 2026

- **A track far down a list is gone to in one step,** and the playlist goes on after it ([#65]).
- A playlist chosen behind a station plays as it was asked for ([#61]).
- A shuffle or a repeat that Music lets go by is said in words ([#62]).
- After a look at Music that failed, the helper looks again within a second ([#71]).
- Play Next knows a track of a classical album by its movement and its time ([#80]).

### 0.3.11, Dec 25, 2026

- **For iPhone, iPad and Apple TV:** a place for every remote, and words for a device with no camera ([#34]).
- The library's songs are found in the helper's own list, and the playlists are read a column at a time ([#36], [#43]).
- The playing track has its own cover where Apple's search leaves its album out, and the searches for covers leave room for whoever types ([#48], [#49]).
- A remote that joins another is told where the track is now ([#51]).

### 0.3.10, Dec 25, 2026

- A connection that macOS refused for want of a port is opened again ([#29]).
- The helper's certificate is read before it is kept, and covers are fetched by four workers ([#31]).

### 0.3.9, Dec 25, 2026

- The words beside the passcode say to click Music's OK ([#27]).

### 0.3.8, Dec 25, 2026

- **Up Next:** what Music plays next ([#26]).
- Pictures of up to 1,200 pixels ([#24]).

### 0.3.7, Dec 25, 2026

- The helper has an icon ([#22]).

### 0.3.6, Dec 25, 2026

- A station that is on already is told from a fault, and a cover is found by its album ([#17]).

### 0.3.5, Dec 25, 2026

- **A released helper installs with no GitHub account** ([#15]).
- **A station plays by its link,** and the stations are kept for the remotes ([#16]).

### 0.3.4, Dec 24, 2026

- **The playing track can be added to one of the listener's playlists** ([#11]).
- The cover of a playing catalog track is found by its words when it is not known ([#10]).
- The helper says whether a newer one is released ([#12]).

### 0.3.3, Dec 24, 2026

- **A star for the playing track:** whether it is a favourite, and a remote can mark it ([#7]).

### 0.3.2, Dec 24, 2026

- The lines of Apple Music's results have their covers ([#6]).

### 0.3.1, Dec 24, 2026

- The cover of a catalog track comes from Apple, since Music gives another track's ([#3]).

### 0.3.0, Dec 24, 2026

The first public release, signed and notarized. The helper watches Music and what RateCue says of the format, searches Apple Music and the library, plays what is chosen, shuffles a playlist and puts a track next. It can ask Apple for Apple Music's Home as well, and Apple has given this helper none to this day. Paired remotes reach it over the home network, encrypted. Its builds are numbered from here on.

## The app for Android

### 0.4.6, Dec 31, 2026

- **A tap that may have been lost is said.** A Mac that has just fallen asleep answers nothing, and the app notices it some seconds later. A tap on the controls in between was dropped without a word. The app says now: "That may not have reached the Mac. If nothing has changed once it is connected, tap again." It sends nothing again by itself ([#289]).

### 0.4.5, Dec 31, 2026

- **The end of the lyrics says whose they are.** Under the last line: "Lyrics belong to their writers and publishers. Provided by LRCLIB, a community database. RateCue Remote claims no rights in them." ([#277])

### 0.4.4, Dec 29, 2026

- **The lyrics light up in time on a tablet.** A line was wholly bright 0.13 seconds after its time, and after the app was opened up to 0.07 seconds later still for a whole song ([#242]).

### 0.4.3, Dec 29, 2026

- **The second of two quick taps does nothing** where the first has put something else under the finger. It played, paused or moved the music ([#204], [#206]).
- **A tap just as something changes by itself does nothing there.** It paused the music, or played a song nobody chose ([#210]).
- **A search plays the song that was tapped,** and not the one below it ([#211]).
- The app's icon brings back what was open, also for whoever first opened the app from Android's installer ([#206]).
- A pairing link says which pairing it takes the place of ([#216]).

### 0.4.2, Dec 28, 2026

- A remote that stays connected for days no longer shows the position ahead of the music ([#193]).
- A VPN that keeps the app from the helper is named ([#197]).
- Back and next are whole in half of a phone's screen, and a song's words have room in a tablet's smallest window. The camera's picture is upright after a tablet was turned right round ([#197]).

### 0.4.1, Dec 28, 2026

- **Long words can be read to their end.** They stay by their length, and the bar at the foot of the library has as many lines as they take ([#183]).

### 0.4.0, Dec 28, 2026

- **Lyrics on a tablet,** from LRCLIB, for a listener who has said yes to it ([#162]).
- After an add that the helper could not confirm, the playlists are read again ([#170]).

### 0.3.2, Dec 28, 2026

- **The app asks before a song put next makes the music louder** ([#139]).
- Presentation Mode keeps still while the DAC follows, and gives large letters room ([#136]).
- The bits that reach the device are said to be worked out, and not measured ([#135]).
- An add to a playlist whose answer was lost is not taken for one that was never sent ([#164]).

### 0.3.1, Dec 27, 2026

- **Presentation Mode,** and how a track was mastered ([#130]).
- **Twelve digits to pair by,** and a track that Music does not play is said to be one ([#126]).
- The first screen says how to get the helper and RateCue ([#132]).
- "Remote" for "handset" in what a person reads ([#123]).

### 0.3.0, Dec 27, 2026

- How a DAC that differs from the track is shown is the listener's to choose ([#115]).

### 0.2.9, Dec 26, 2026

- **Whether the DAC has the track's format** ([#110]).

### 0.2.8, Dec 26, 2026

- **What Music turns a track to by itself** is shown, apart from a volume slider that is not at full ([#101]).
- The mark of an explicit song, and "Clean version" under a clean one ([#95]).
- Covers in Up Next ([#97]).
- A search that lacks the originals is sent once more by itself ([#99]).

### 0.2.7, Dec 26, 2026

- An arrow leads out of Settings and of pairing ([#92]).

### 0.2.6, Dec 26, 2026

- **A button that opens Music,** where the app says that Music is not open on the Mac ([#86]).

### 0.2.5, Dec 26, 2026

- **A phone with Android 7.0 no longer loses its whole network** a second after the app has connected. Below Android 14 the app looks for the helper in a way of its own now ([#85]).
- The app says when the device's own network is the reason that nobody is reached, and after a typed code which number to compare ([#85]).

### 0.2.4, Dec 26, 2026

- **The app is read out by a screen reader** ([#82], [#83]).
- A newer app's page opens from Settings, and Settings keeps its place ([#79]).
- The pairing names RateCue's menu ([#77]).

### 0.2.3, Dec 26, 2026

- **What is on show stays,** through a look that fails, a look at another list, and a turn of the device ([#70], [#72]).
- Titles have two lines, and the largest letters have room ([#69]).
- The code is in sight while it is typed, and shuffle and repeat take one tap at a time ([#63]).
- The words that say why a line is dimmed can be read, and those that say that a list did not come show that a tap asks again ([#59], [#68]).
- A large number has its comma, as in "30,036 songs" ([#56]). With a language that is read from the right the screens are laid out as with every other ([#73]).

### 0.2.2, Dec 25, 2026

- **The helper is looked for anew when nobody is reached,** and followed to a new address ([#35], [#39]).
- The position stays where it was let go ([#39]).
- The app says where Apple Music lists fewer tracks than an album has ([#40], [#44]).
- Among several songs of one name only the one that plays is marked ([#50]).
- A pairing goes on when the device is turned, and the button that stops the scanning is in sight on a small tablet's side ([#46], [#47]).

### 0.2.1, Dec 25, 2026

- A small tablet keeps the tablet's layout ([#33]).

### 0.2.0, Dec 25, 2026

- **On a tablet** the library and Now Playing are on the screen together ([#23]).
- **Up Next:** what is queued ([#25]).
- The words beside the passcode say not to press Return or Enter, with which Music 1.7.3 quits ([#28]).

### 0.1.2, Dec 25, 2026

- The app has a mark of its own, in the look of RateCue's ([#21]).

### 0.1.1, Dec 25, 2026

- A start page to listen from, with the stations that are kept at the Mac ([#19]).

### 0.1.0, Dec 25, 2026

The first release. The app pairs by the QR code or the six digits that the helper shows, and shows what plays with its format and its picture. It searches Apple Music and the library, plays an album, a playlist or a song, shuffles a playlist and puts a song next. It marks a favourite, adds the playing track to a playlist, and says when a newer app or helper is released.

## The app for iPhone, iPad and Apple TV

It goes to my own devices by TestFlight, and nobody else can get a build yet. Whoever wants it now builds it from this source, as [its page](Apple/README.md#how-it-gets-onto-a-device) says. The builds up to 1313 were 0.1.0, each with a number of its own. From the first beta's set on a build has the set's version.

### In `main`, for the next one

- **Try without a Mac.** The first screen has a button for a demo with made-up music, for whoever has the app and no Mac set up yet. It plays nothing, looks for no Mac and sends nothing, and "Demo" stands on every page of it ([#270]).

### 0.4.3, build 1390, Dec 31, 2026

- **A tap that may have been lost is said.** A Mac that has just fallen asleep answers nothing, and the app notices it after up to 10 seconds. What was tapped on the controls in that time was dropped without a word. The app says now: "That may not have reached the Mac. If nothing has changed once it is connected, tap again." It sends nothing again by itself ([#290]).

### 0.4.2, build 1389, Dec 31, 2026

- **The end of the lyrics says whose they are.** Under the last line: "Lyrics belong to their writers and publishers. Provided by LRCLIB, a community database. RateCue Remote claims no rights in them." It stands there with the words of LRCLIB alone, and not where a track has none ([#278]).

### 0.4.1, build 1388, Dec 29, 2026

- **The lyrics light up in time on an iPad and on an Apple TV.** A line was white up to 0.18 seconds after its time, even where the app knew exactly where the music was ([#241]).

### 0.4.0, build 1349, Dec 29, 2026

- With very large letters the line at the head of Now Playing on an iPhone no longer cuts its longest sentences ([#231]).

### Build 1313, Dec 29, 2026

- **The transport is beside the lyrics on an Apple TV** ([#188]).
- **The second of two quick taps does nothing** where the first has put something else under the finger, and neither does a tap just as something changes by itself ([#207], [#210]). Taps on Pause get through all the same while what plays is shown alone ([#222]).
- A pairing link says which pairing it takes the place of ([#221]).
- Long words stay by their length and are not cut, and the bar shows no other song's cover beside a chosen song's name ([#183], [#189]).
- On an iPad a turn keeps the place in lyrics that have no times ([#182]). In the light look, a page that lies over another on an Apple TV has that look too ([#190]).
- A remote that stays connected for days no longer shows the position ahead of the music ([#193]).

### Build 1097, Dec 28, 2026

- **Lyrics, on an Apple TV and on an iPad** ([#151], [#176]).
- After an add that could not be confirmed the playlists are read again, and an add whose answer was lost is not taken for one that was never sent ([#164], [#171]).

### Build 937, Dec 27, 2026

- What the first build showed on my devices is mended: the pairing form names a guest network as a reason for an empty list, and says "remote" for "handset".

### Build 801, Dec 27, 2026

The first build on an iPhone, an iPad and an Apple TV: the three apps do what the Android app does on a phone and on a tablet.

[#3]: https://github.com/troylefevre65/RateCue-Remote/pull/3
[#6]: https://github.com/troylefevre65/RateCue-Remote/pull/6
[#7]: https://github.com/troylefevre65/RateCue-Remote/pull/7
[#10]: https://github.com/troylefevre65/RateCue-Remote/pull/10
[#11]: https://github.com/troylefevre65/RateCue-Remote/pull/11
[#12]: https://github.com/troylefevre65/RateCue-Remote/pull/12
[#15]: https://github.com/troylefevre65/RateCue-Remote/pull/15
[#16]: https://github.com/troylefevre65/RateCue-Remote/pull/16
[#17]: https://github.com/troylefevre65/RateCue-Remote/pull/17
[#19]: https://github.com/troylefevre65/RateCue-Remote/pull/19
[#21]: https://github.com/troylefevre65/RateCue-Remote/pull/21
[#22]: https://github.com/troylefevre65/RateCue-Remote/pull/22
[#23]: https://github.com/troylefevre65/RateCue-Remote/pull/23
[#24]: https://github.com/troylefevre65/RateCue-Remote/pull/24
[#25]: https://github.com/troylefevre65/RateCue-Remote/pull/25
[#26]: https://github.com/troylefevre65/RateCue-Remote/pull/26
[#27]: https://github.com/troylefevre65/RateCue-Remote/pull/27
[#28]: https://github.com/troylefevre65/RateCue-Remote/pull/28
[#29]: https://github.com/troylefevre65/RateCue-Remote/pull/29
[#31]: https://github.com/troylefevre65/RateCue-Remote/pull/31
[#33]: https://github.com/troylefevre65/RateCue-Remote/pull/33
[#34]: https://github.com/troylefevre65/RateCue-Remote/pull/34
[#35]: https://github.com/troylefevre65/RateCue-Remote/pull/35
[#36]: https://github.com/troylefevre65/RateCue-Remote/pull/36
[#39]: https://github.com/troylefevre65/RateCue-Remote/pull/39
[#40]: https://github.com/troylefevre65/RateCue-Remote/pull/40
[#43]: https://github.com/troylefevre65/RateCue-Remote/pull/43
[#44]: https://github.com/troylefevre65/RateCue-Remote/pull/44
[#46]: https://github.com/troylefevre65/RateCue-Remote/pull/46
[#47]: https://github.com/troylefevre65/RateCue-Remote/pull/47
[#48]: https://github.com/troylefevre65/RateCue-Remote/pull/48
[#49]: https://github.com/troylefevre65/RateCue-Remote/pull/49
[#50]: https://github.com/troylefevre65/RateCue-Remote/pull/50
[#51]: https://github.com/troylefevre65/RateCue-Remote/pull/51
[#56]: https://github.com/troylefevre65/RateCue-Remote/pull/56
[#59]: https://github.com/troylefevre65/RateCue-Remote/pull/59
[#61]: https://github.com/troylefevre65/RateCue-Remote/pull/61
[#62]: https://github.com/troylefevre65/RateCue-Remote/pull/62
[#63]: https://github.com/troylefevre65/RateCue-Remote/pull/63
[#65]: https://github.com/troylefevre65/RateCue-Remote/pull/65
[#68]: https://github.com/troylefevre65/RateCue-Remote/pull/68
[#69]: https://github.com/troylefevre65/RateCue-Remote/pull/69
[#70]: https://github.com/troylefevre65/RateCue-Remote/pull/70
[#71]: https://github.com/troylefevre65/RateCue-Remote/pull/71
[#72]: https://github.com/troylefevre65/RateCue-Remote/pull/72
[#73]: https://github.com/troylefevre65/RateCue-Remote/pull/73
[#77]: https://github.com/troylefevre65/RateCue-Remote/pull/77
[#79]: https://github.com/troylefevre65/RateCue-Remote/pull/79
[#80]: https://github.com/troylefevre65/RateCue-Remote/pull/80
[#82]: https://github.com/troylefevre65/RateCue-Remote/pull/82
[#83]: https://github.com/troylefevre65/RateCue-Remote/pull/83
[#85]: https://github.com/troylefevre65/RateCue-Remote/pull/85
[#86]: https://github.com/troylefevre65/RateCue-Remote/pull/86
[#87]: https://github.com/troylefevre65/RateCue-Remote/pull/87
[#88]: https://github.com/troylefevre65/RateCue-Remote/pull/88
[#92]: https://github.com/troylefevre65/RateCue-Remote/pull/92
[#94]: https://github.com/troylefevre65/RateCue-Remote/pull/94
[#95]: https://github.com/troylefevre65/RateCue-Remote/pull/95
[#96]: https://github.com/troylefevre65/RateCue-Remote/pull/96
[#97]: https://github.com/troylefevre65/RateCue-Remote/pull/97
[#98]: https://github.com/troylefevre65/RateCue-Remote/pull/98
[#99]: https://github.com/troylefevre65/RateCue-Remote/pull/99
[#100]: https://github.com/troylefevre65/RateCue-Remote/pull/100
[#101]: https://github.com/troylefevre65/RateCue-Remote/pull/101
[#108]: https://github.com/troylefevre65/RateCue-Remote/pull/108
[#109]: https://github.com/troylefevre65/RateCue-Remote/pull/109
[#110]: https://github.com/troylefevre65/RateCue-Remote/pull/110
[#113]: https://github.com/troylefevre65/RateCue-Remote/pull/113
[#115]: https://github.com/troylefevre65/RateCue-Remote/pull/115
[#116]: https://github.com/troylefevre65/RateCue-Remote/pull/116
[#118]: https://github.com/troylefevre65/RateCue-Remote/pull/118
[#122]: https://github.com/troylefevre65/RateCue-Remote/pull/122
[#123]: https://github.com/troylefevre65/RateCue-Remote/pull/123
[#124]: https://github.com/troylefevre65/RateCue-Remote/pull/124
[#125]: https://github.com/troylefevre65/RateCue-Remote/pull/125
[#126]: https://github.com/troylefevre65/RateCue-Remote/pull/126
[#127]: https://github.com/troylefevre65/RateCue-Remote/pull/127
[#129]: https://github.com/troylefevre65/RateCue-Remote/pull/129
[#130]: https://github.com/troylefevre65/RateCue-Remote/pull/130
[#132]: https://github.com/troylefevre65/RateCue-Remote/pull/132
[#135]: https://github.com/troylefevre65/RateCue-Remote/pull/135
[#136]: https://github.com/troylefevre65/RateCue-Remote/pull/136
[#137]: https://github.com/troylefevre65/RateCue-Remote/pull/137
[#139]: https://github.com/troylefevre65/RateCue-Remote/pull/139
[#142]: https://github.com/troylefevre65/RateCue-Remote/pull/142
[#150]: https://github.com/troylefevre65/RateCue-Remote/pull/150
[#151]: https://github.com/troylefevre65/RateCue-Remote/pull/151
[#153]: https://github.com/troylefevre65/RateCue-Remote/pull/153
[#162]: https://github.com/troylefevre65/RateCue-Remote/pull/162
[#164]: https://github.com/troylefevre65/RateCue-Remote/pull/164
[#165]: https://github.com/troylefevre65/RateCue-Remote/pull/165
[#166]: https://github.com/troylefevre65/RateCue-Remote/pull/166
[#167]: https://github.com/troylefevre65/RateCue-Remote/pull/167
[#170]: https://github.com/troylefevre65/RateCue-Remote/pull/170
[#171]: https://github.com/troylefevre65/RateCue-Remote/pull/171
[#172]: https://github.com/troylefevre65/RateCue-Remote/pull/172
[#174]: https://github.com/troylefevre65/RateCue-Remote/pull/174
[#176]: https://github.com/troylefevre65/RateCue-Remote/pull/176
[#178]: https://github.com/troylefevre65/RateCue-Remote/pull/178
[#182]: https://github.com/troylefevre65/RateCue-Remote/pull/182
[#183]: https://github.com/troylefevre65/RateCue-Remote/pull/183
[#188]: https://github.com/troylefevre65/RateCue-Remote/pull/188
[#189]: https://github.com/troylefevre65/RateCue-Remote/pull/189
[#190]: https://github.com/troylefevre65/RateCue-Remote/pull/190
[#192]: https://github.com/troylefevre65/RateCue-Remote/pull/192
[#193]: https://github.com/troylefevre65/RateCue-Remote/pull/193
[#197]: https://github.com/troylefevre65/RateCue-Remote/pull/197
[#204]: https://github.com/troylefevre65/RateCue-Remote/pull/204
[#206]: https://github.com/troylefevre65/RateCue-Remote/pull/206
[#207]: https://github.com/troylefevre65/RateCue-Remote/pull/207
[#210]: https://github.com/troylefevre65/RateCue-Remote/pull/210
[#211]: https://github.com/troylefevre65/RateCue-Remote/pull/211
[#216]: https://github.com/troylefevre65/RateCue-Remote/pull/216
[#220]: https://github.com/troylefevre65/RateCue-Remote/pull/220
[#221]: https://github.com/troylefevre65/RateCue-Remote/pull/221
[#222]: https://github.com/troylefevre65/RateCue-Remote/pull/222
[#223]: https://github.com/troylefevre65/RateCue-Remote/pull/223
[#224]: https://github.com/troylefevre65/RateCue-Remote/pull/224
[#231]: https://github.com/troylefevre65/RateCue-Remote/pull/231
[#240]: https://github.com/troylefevre65/RateCue-Remote/pull/240
[#241]: https://github.com/troylefevre65/RateCue-Remote/pull/241
[#242]: https://github.com/troylefevre65/RateCue-Remote/pull/242
[#255]: https://github.com/troylefevre65/RateCue-Remote/pull/255
[#259]: https://github.com/troylefevre65/RateCue-Remote/pull/259
[#270]: https://github.com/troylefevre65/RateCue-Remote/pull/270
[#275]: https://github.com/troylefevre65/RateCue-Remote/pull/275
[#277]: https://github.com/troylefevre65/RateCue-Remote/pull/277
[#278]: https://github.com/troylefevre65/RateCue-Remote/pull/278
[#289]: https://github.com/troylefevre65/RateCue-Remote/pull/289
[#290]: https://github.com/troylefevre65/RateCue-Remote/pull/290
[#306]: https://github.com/troylefevre65/RateCue-Remote/pull/306
[#307]: https://github.com/troylefevre65/RateCue-Remote/pull/307
