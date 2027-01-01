// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore

/// The helper: it answers each request of the protocol, watches Music and RateCue's status while a
/// handset is connected, and sends the state when it changes. Where Music has paused for an error of its
/// own it is told to go on, whether a handset is connected or not: `AfterAnError` has when.
///
/// Four queues share the work. The server's queue owns the connections and the last state sent.
/// The Music queue is the only place Music is talked to, and a play sequence holds it until it ends
/// or is replaced. The search queue asks Apple's search service, one request at a time. The home
/// queue asks Apple Music for the listener's Home, one request at a time, and waits for no other.
///
/// Whatever is on the Music queue waits for what is before it, and one question that Music leaves
/// unanswered holds the queue for ten seconds. Three rules keep that wait from doing harm. They
/// were written on Dec 22, 2026, after taps on a remote reached Music in one burst, 25 seconds and
/// more after they were made and after the remote had gone. A command is sent to Music within
/// `commandWithin` of being asked for, or not at all. While Music is not answering it is sent
/// nothing but the question about what is playing. And no more than one look at Music waits in the
/// queue, however many were asked for.
public final class HelperRuntime: RemoteBackend {
    public struct Parts {
        public var music: any MusicControlling
        public var pacing: any Pacing
        public var rateCue: () -> RateCueStatus?
        public var catalog: any CatalogSearching
        /// The picture Music holds for its current track, when that is the track with this database
        /// identifier, or why there is none.
        public var artwork: (_ databaseID: Int) throws -> PictureTiming.Answer
        public var country = "us"
        /// The longest a search of the catalog waits for the originals that Apple's search leaves
        /// out, for all it asks for them together, and how long after the request came it waits for
        /// them at most. A handset gives an answer 13 seconds.
        public var originalsWithin = 6.0
        public var originalsUntil = 10.0
        public var clock: () -> Date = { Date() }
        /// The longest a client that has said hello waits for a fresh look at Music. After it the
        /// client is told that Music is not answering.
        public var helloWithin = 3.0
        /// The longest a command may take from when it reaches the helper to when it is sent to Music:
        /// its turn with Music, and before that the lookup of a catalog track's album. One that has
        /// taken longer is not sent: whoever tapped has seen nothing happen and has tapped again, or has
        /// moved on.
        public var commandWithin = 5.0
        /// For how long Music is still looked at once a second after a look last found it playing.
        /// What it says as one track gives way to the next is over in a moment, and no remote is to
        /// show that until a look five seconds later.
        public var looksOnFor = 10.0
        /// How long what was read of the library, or of a playlist, answers for it before Music is
        /// asked again. A handset pages through a list and goes from list to list in that time.
        public var libraryKeptFor = 60.0
        /// The same for a request that asks for a fresh reading: Music is not asked again for
        /// what it was asked this short a time ago.
        public var libraryFreshAfter = 5.0
        /// True for a `play` to turn Music's shuffle off when it is on, so that a choice that was not
        /// asked for shuffled plays in its order. False to leave Music's shuffle as the listener has
        /// it. It undoes a shuffle turned on at the Mac, and is the owner's to say: the plan has it.
        public var playTurnsShuffleOff = true
        /// True for a `play` to turn Music's repeat off when it stands at one track over and over,
        /// so that what was chosen goes on to its next track. A repeat of everything is left as the
        /// listener has it. False to leave Music's repeat alone. It is the owner's to say: on
        /// Dec 23, 2026 the owner called tracks that play again without end the fault to mend.
        public var playEndsRepeatOfOne = true
        /// How far into a track Music is before it is asked for the track's picture, in seconds.
        /// Asked sooner, Music has stopped answering everyone for a minute: `PictureTiming` has it.
        public var pictureAfter = PictureTiming.after
        /// The same for a track that Music streams from the account's cloud library.
        public var pictureAfterFromTheCloud = PictureTiming.afterFromTheCloud
        /// For such a track, how long Music is not asked for the picture after a handset said hello
        /// or a remote's command was sent. A listener takes up the handset to tap something, and a
        /// Music that has stopped answering is sent none of it.
        public var pictureQuietFor = 5.0
        /// After Music stopped answering when it was asked for a track's picture, how long it is not
        /// asked for that track's again. A handset with no picture goes on asking for minutes.
        public var pictureNotAskedAgainFor = 600.0
        /// How long the picture Music gave of a track of the library is that track's picture, with
        /// Music not asked for it again, whichever handset asks and at whatever size. Asking is what
        /// has stopped Music answering, and with a phone and a tablet connected it was asked twice
        /// for each such track. A picture the listener changes in Music is had after that long.
        public var pictureGoodFor = 3_600.0
        /// The longest a request for a picture is kept while its track comes that far. A handset
        /// gives an answer 13 seconds.
        public var pictureKeptFor = 8.0
        /// The stations kept at the Mac for the remotes, read each time a handset asks for Home.
        public var stations: () -> [KeptStation] = { [] }
        /// What reads Music's list of what comes next. Nil for a helper with no way to it, which says
        /// so when asked.
        public var upNext: (any UpNextReading)?
        /// What reads the playing track's picture from Music's own Remote service, for a track of the
        /// catalog whose cover Apple's search service does not give. Nil for a helper with no way to
        /// it: such a track then has no picture. It may be the same object as `upNext`, since both
        /// are asked on one queue.
        public var playingPicture: (any PlayingPictureReading)?
        /// What reads the numbers the library's albums have in Apple's store, by the same service, for
        /// the covers of the library's tracks in Up Next, and of a playing one that streams from the
        /// cloud library. Nil for a helper with no way to it, which names no cover for them. It may be
        /// the same object as `upNext` too, although it is asked on a queue of its own.
        public var libraryNumbers: (any LibraryNumbering)?
        /// How long those numbers are good, unless the list has a track of the library that is not
        /// among them. All of them come in one answer, which is long for a large library.
        public var libraryNumbersKeptFor = 3_600.0
        /// How long the list waits for them. When it goes out without them, the next one has them.
        public var libraryNumbersWaitedFor = 1.0
        /// How long Music is left alone with that question after it was asked, whatever it answered. When
        /// it gave none several times in a row, it is twice as long after each further one, up to 64 times.
        public var libraryNumbersNotAskedAgainFor = 60.0
        /// What has Music go straight to a chosen track, by the same service. Nil for a helper with no
        /// way to it: a track of an album is then skipped to, and a track further down a playlist
        /// played by itself. It may be the same object as `upNext` too.
        public var straight: (any LinedUpPlaying)?
        /// Makes what pairs the helper with Music, by which it becomes one of Music's remotes. Asked
        /// for it once, and what it made is opened each time. Nil for a helper with no way to it,
        /// which says so when asked.
        public var musicPairing: (() throws -> any MusicPairing)?
        /// How long such a pairing waits for somebody to type its passcode at the Mac.
        public var musicPairingOpenFor = 300.0
        /// How long Music has, once it was given the helper's key, to let the helper in by it.
        public var musicLetsInWithin = 20.0
        /// Has macOS open Music when it is not open. `done` is called once, from any thread: with nil
        /// when Music is open, and with the reason, for the log, when macOS did not open it. It is
        /// called on a queue of its own. Nil for a helper with no way to it, which says so when asked
        /// and offers it to no remote.
        public var openMusic: ((_ done: @escaping (_ whyNot: String?) -> Void) -> Void)?
        /// The longest a remote that asked for Music to be opened waits for macOS's word on it. After
        /// it the remote is told that macOS was asked, and the state says the rest.
        public var musicOpenedWithin = 5.0
        /// How long Music is looked for each second once a remote asked for it, and has to be there.
        /// After it macOS is asked anew when a remote asks again.
        public var musicComesWithin = 20.0
        /// How long a station's track is played before the remotes are told its level: `StationWatch` has why.
        public var levelSettlesAfter = 3.0
        /// When the Mac last woke from sleep, 0 for never.
        public var lastWake: () -> Double = { 0 }
        /// Tells macOS that a user is active, so that a Mac that the network woke wakes fully: `AfterASleep` has
        /// why. It also turns the screen on, which a track that is put next needs.
        /// False when macOS did not take it. Nil for a helper with no way to it, which does without.
        public var saySomebodyIsThere: (() -> Bool)?
        /// A service outside the Mac that has the words of tracks. Nil for a helper with no way to one,
        /// which says so when asked. `LyricsLookup` has when it is asked, and it is told of no track before
        /// a remote's listener has said that it may be.
        public var lyrics: (any LyricsService)?
        /// After it gave no answer, how long it is left alone, unless it said that it takes longer.
        public var lyricsNotAskedAgainFor = 10.0
        /// Apple Music's Home. Nil for a helper with no way to it, which says so when asked.
        public var home: (any HomeProviding)?
        /// What gets the cover of a catalog album from Apple's image host. Nil for a helper that has
        /// every picture from Music, as every helper did until Dec 24, 2026.
        public var covers: (any CoverFetching)?
        /// Whether the person at the Mac has turned Home on, and the way to keep what they choose.
        /// Off until it is turned on: while it is off the helper asks Apple nothing in the name of
        /// the listener's account, whatever macOS says the helper may do.
        public var homeIsOn: () -> Bool = { false }
        public var keepHomeOn: (Bool) throws -> Void = { _ in }
        /// How long what Apple Music gave for Home answers before Apple is asked again. A handset
        /// keeps what it was given for a minute, and asks each time its Apple Music list comes in
        /// front after that.
        public var homeKeptFor = 600.0
        /// After Apple gave no Home, how long it is not asked again. A handset asks again at a tap
        /// on the words that say so.
        public var homeNotAskedAgainFor = 15.0
        /// True to give a handset only the lines of Home that the helper plays, which are albums of
        /// the catalog and stations. False to name Apple Music's playlists as well, with nothing to
        /// play them. It is the owner's to say: the plan has what Apple's agreement says of it.
        public var homeGivesOnlyWhatPlays = true
        /// Where the project's releases are published, for the check for updates. Nil for a helper
        /// with no way to it, which says so when asked.
        public var releases: (any ReleaseLooking)?
        /// Whether the check for updates is turned on at the Mac, and the way to keep what is chosen
        /// there. It is on until it is turned off: the owner asked for the check on Dec 24, 2026.
        public var updatesAreOn: () -> Bool = { true }
        public var keepUpdatesOn: (Bool) throws -> Void = { _ in }
        /// How long what was found of the releases answers before they are looked at again: a day.
        /// Nothing is looked at by a clock. A handset or the Mac asks, and then this decides.
        public var updatesKeptFor = 86_400.0
        /// The same for a request that says to look now: the releases are not asked for again
        /// this short a time after they were. An address with no login is given sixty answers an hour.
        public var updatesFreshAfter = 300.0
        /// After the place gave no answer, how long it is not asked again.
        public var updatesNotAskedAgainFor = 60.0
        /// The helper that answers, which the newest release is held against.
        public var installed = InstalledHelper(
            version: RemoteServer.helperVersion, build: RemoteServer.helperBuild, commit: RemoteServer.helperCommit
        )

        public init(
            music: any MusicControlling, pacing: any Pacing, rateCue: @escaping () -> RateCueStatus?,
            catalog: any CatalogSearching, artwork: @escaping (_ databaseID: Int) throws -> PictureTiming.Answer
        ) {
            self.music = music
            self.pacing = pacing
            self.rateCue = rateCue
            self.catalog = catalog
            self.artwork = artwork
        }
    }

    private let parts: Parts
    /// Music, with each call to it timed. Used on the Music queue.
    private let music: TimedMusic
    private let service: MusicService
    private let server: RemoteServer
    private let serverQueue: DispatchQueue
    private let musicQueue: DispatchQueue
    private let searchQueue = DispatchQueue(label: "org.ratecue.remote.search")
    private let homeQueue = DispatchQueue(label: "org.ratecue.remote.home")
    /// The releases are asked for here, one request at a time, and wait for nothing else.
    private let updatesQueue = DispatchQueue(label: "org.ratecue.remote.updates")
    /// Music's own Remote service is asked here, one request at a time: for what Music has lined up,
    /// and for the playing track's picture. Music is not asked through its scripting, so this waits
    /// for nothing on the Music queue, and nothing there waits for it.
    private let upNextQueue = DispatchQueue(label: "org.ratecue.remote.upnext")
    /// The same service is asked here for the numbers of the library's albums. They come for the whole
    /// library at once, which can take Music long, and neither a list nor a tap is to wait for that.
    private let libraryQueue = DispatchQueue(label: "org.ratecue.remote.library-numbers")
    /// macOS is asked to open Music here, so that no connection waits for that.
    private let openingQueue = DispatchQueue(label: "org.ratecue.remote.opening")

    // Owned by the server's queue.
    private var lastState: RemoteState?
    /// Whether the place in the track is off from where the remotes have it.
    private var placeTold = PlaceTold()
    private var lastStateAt = 0.0
    private var clients = 0
    /// How old a state may be and still be the first thing a client is told.
    public static let freshFor = 2.0
    /// The clients that have said hello and wait for a fresh look at Music.
    private var greetings: [Greeting] = []
    /// True while a look at Music asked for by a hello is queued or under way.
    private var lookQueuedForHello = false
    /// When the first question Music left unanswered was put to it, while it still does not answer.
    private var unansweredSince: Double?
    /// Music being opened because a remote asked for it, until it answers a look.
    private var opening: Opening?
    /// The words of tracks. It has a queue of its own for asking for them.
    private lazy var lyrics = LyricsLookup(
        service: parts.lyrics, notAskedAgainFor: parts.lyricsNotAskedAgainFor, serverQueue: serverQueue,
        track: { [weak self] in self?.lastState?.track }, log: { [weak self] in self?.server.log($0) }
    )

    /// Music being opened. Owned by the server's queue.
    private struct Opening {
        let asked: Double
        /// True once macOS has said that Music is open.
        var macOSOpenedIt = false
        /// The requests that wait for macOS's word.
        var waiting: [(id: Int, reply: (String) -> Void)]
    }

    /// A client that has said hello and has yet to be told the state. Owned by the server's queue.
    private final class Greeting {
        private var reply: (([String: Any]) -> Void)?

        init(_ reply: @escaping ([String: Any]) -> Void) { self.reply = reply }

        var isAnswered: Bool { reply == nil }

        func answer(_ state: [String: Any]) {
            reply?(state)
            reply = nil
        }
    }

    // Owned by the Music queue.
    private var timer: DispatchSourceTimer?
    private var ticksSincePoll = 0
    private var lastPlayer = PlayerState.stopped
    /// When a look last found Music playing, by the continuous clock.
    private var lastPlayedAt = -Double.infinity
    /// When a remote last had Music go to another track, by the same clock.
    private var remotesWentOnAt = -Double.infinity
    /// How long after that the remotes have been told of the track at the latest, in seconds. The looks that follow a
    /// command are over after one.
    static let toldWithin = 3.0
    private var between = BetweenTracks()
    private var standstill = Standstill()
    private var afterASleep: AfterASleep
    private var station = StationWatch()
    private var afterAnError = AfterAnError()
    /// How soon Music is looked at again after a look that fell between two tracks.
    static let looksAgainAfter = 0.4
    /// When Music was first seen "paused" with nothing loaded, if it still is.
    private var stuckSince: Double?
    static let stuckAfter = 3.0
    /// The track that plays, and since when it has played without a break, by the continuous clock
    /// and as far as the helper's looks at Music can tell, with where it was at the last look. Nil
    /// while nothing plays.
    private var underWay: (databaseID: Int, since: Double, position: Double)?
    private var lookedAt: Double?
    /// How far from where it would be, had it played on, a track is found when it was moved along or
    /// stood paused since the last look, in seconds. A look takes a part of a second.
    static let brokenOffBy = 3.0
    /// The last pictures Music gave of tracks of the library, each under its track, in the largest
    /// size a handset can ask for. One is given in place of asking Music for as long as `pictureGoodFor`
    /// says, and after that where Music is not to be asked.
    private var musicsPictures = KeptPictures(most: 40, mostBytes: 12 * 1_024 * 1_024)
    /// The track whose picture Music last stopped answering over, and when.
    private var stoppedOver: (databaseID: Int, at: Double)?

    // Owned by the search queue.
    private var limiter = SearchLimiter()
    /// How many of a minute's searches a cover leaves to whoever types. A playing track whose cover no
    /// search finds takes four, and somebody who skips through a station would find them all gone.
    /// Its cover can be had from Music as well, and an answer to a search cannot. A list that comes
    /// on show has many covers at once, and one that is not looked for now is asked for again.
    static let searchesLeftToWhoeverTypes = 8
    private var songAnswers = RecentAnswers<Found<CatalogTrack>>()
    private var albumAnswers = RecentAnswers<Found<CatalogAlbumSummary>>()
    /// What a search gave, and whether the originals the service leaves out were looked for. Where
    /// they were not, `againAfter` has the seconds after which the same search may have them.
    private struct Found<Line: Sendable>: Sendable {
        var lines: [Line]
        var hasOriginals = false
        var againAfter: Int?
    }
    /// The seconds after which a search may be sent again whose originals did not come in time, or
    /// were not waited for.
    static let originalsAgainAfter = 3
    /// The lists of artists the originals are taken from. An artist's list is the same an hour on,
    /// and somebody who types on looks for the same artist.
    private var artistsSongs = RecentAnswers<ArtistsSongs>(capacity: 40, lifetime: 3_600)
    private var artistsAlbumLists = RecentAnswers<[CatalogAlbumSummary]>(capacity: 40, lifetime: 3_600)
    /// An artist's songs as far as they were asked for: `whole` when there were no more.
    private struct ArtistsSongs: Sendable {
        let songs: [CatalogTrack]
        let whole: Bool
    }
    /// How many songs are asked for of each artist: of one or two, and of three. Apple's service takes
    /// a second for a hundred, and two or three for two hundred, which is the most it gives. They are
    /// asked for where nothing else has what was typed.
    static let songsOfEach = 100
    static let songsOfEachOfThree = 50
    static let mostSongsOfAnArtist = 200
    /// The artists somebody has named in a search, by their numbers. Whoever types on for a song may
    /// have nothing by its artist in the answer, and need not have the service asked who it is.
    private var artistsNamed: [Int: String] = [:]
    static let mostArtistsNamed = 200
    /// Why the originals were last not looked for, for the log.
    private var lastNoOriginals = ""
    /// The covers whose addresses the search service gave, and the pictures fetched of them. Both are
    /// behind `coverLock`: albums are looked up on the search queue, and a picture is asked for on
    /// Music's.
    private let coverLock = NSLock()
    /// Covers for the lines of a list are fetched here, four at a time at most, so that a screenful
    /// of them neither waits behind a search nor opens a connection for every line at once.
    private let coverFetches = FewAtATime(label: "org.ratecue.remote.covers", most: 4)
    /// The address of such a cover is looked for here when no answer has named it, one cover at a
    /// time. Each step of that has a turn of its own on the search queue, so that whoever types waits
    /// behind one step at most.
    private let coverSearches = FewAtATime(label: "org.ratecue.remote.cover-searches", most: 1)
    /// The playing track's cover is fetched here, one request at a time: where two remotes ask for it
    /// at once, the second is given what came for the first. It waits behind no search and no list.
    private let playingCoverQueue = DispatchQueue(label: "org.ratecue.remote.playing-cover")
    private var lastCoverNotGiven = ""
    private var knownCovers = KnownCovers()
    /// The playing tracks of the catalog that Apple's search service was asked for by their words
    /// and did not have, by the key `KnownCovers` keeps a track under. Under the cover lock.
    private var notFoundByTheirWords: [String] = []
    static let notFoundKept = 400
    /// The lines of Up Next whose cover has a name made of words, by that name. Under the cover lock.
    private var linesNamed: [String: NamedLine] = [:]
    private var linesNamedInOrder: [String] = []
    static let linesNamedKept = 1_000
    private struct NamedLine {
        /// What the cover is looked for by. The title is for telling here whether an album has the
        /// song, and is not sent.
        let track: TrackInfo
        /// How many of the ways to look for it have given nothing. They are not gone again.
        var waysWithNothing = 0
    }
    /// The albums whose covers were named by their numbers, or asked for, and whose address no answer
    /// has given yet. The next question for one of them asks for the others with it. Under the cover
    /// lock, as those are that the search service does not have.
    private var albumsWanted: [Int] = []
    private var albumsNotFound: [Int] = []
    /// How many albums one question asks for at most.
    static let albumsAtOnce = 100
    /// Why a cover was last not looked for by its track's words, for the log. On the search queue.
    private var lastNotLookedFor = ""
    /// One for a line of a list is some 25 KB, and one for a tablet's cover some 300.
    private var fetchedCovers = KeptPictures(most: 160, mostBytes: 16 * 1_024 * 1_024)
    private var albums = RecentAnswers<CatalogAlbum>()
    private var artistAnswers = RecentAnswers<[CatalogArtistSummary]>()
    private var artistsAlbums = RecentAnswers<CatalogArtistAlbums>()

    // Owned by the home queue.
    private var keptHome: (value: HomeListing, at: Double)?
    private var homeFailed: (failure: HomeFailure, at: Double)?
    /// The last thing the log has about Home, so that a handset asking again does not write it again.
    private var lastHomeLogged = ""
    // Owned by the updates queue.
    private var keptUpdates: (value: UpdatesAnswer, at: Double)?
    private var updatesFailed: (error: RemoteError, until: Double)?
    private var lastUpdatesLogged = ""
    // Owned by the queue Music is asked for its list on.
    /// The last thing the log has about Music's list.
    private var lastUpNextLogged = ""
    /// The numbers the library's albums have in Apple's store as Music last gave them, when it was
    /// asked for those, and the lines it was asked for them for.
    private var libraryNumbers: (value: LibraryNumbers, at: Double, askedFor: [UpNext.Line])?
    /// How many tracks that Music did not list are remembered as asked for.
    static let unlistedKept = 200
    /// The asking for them that is under way, and when Music was last asked.
    private var libraryAsking: LibraryAsking?
    private var libraryNumbersAskedAt: Double?
    /// How often in a row Music gave none.
    private var libraryAskingsInVain = 0
    private var lastNumbersLogged = ""
    /// What pairs the helper with Music, once it was needed. It is the same one each time: one that
    /// was taken back may stand in Music's sidebar a while longer, and Music would list a second one
    /// beside it, under the same name.
    private var pairingWithMusic: (any MusicPairing)?
    /// The pairing with Music that is open, and until when.
    private var openMusicPairing: (pairing: any MusicPairing, until: Double)?
    /// How many were opened. Each is known by its number.
    private var musicPairings = 0
    /// True when the one last opened ended with the helper among Music's remotes.
    private var musicTookTheHelper = false

    /// True while macOS is asking the person at the Mac whether the helper may use Apple Music.
    private let leaveLock = NSLock()
    private var askingLeave = false

    /// Each choice and each transport command gets the next number. A play sequence stops when the
    /// number has moved on from its own.
    private let generationLock = NSLock()
    private var generation = 0
    /// A search of the catalog as it came: whose it is, which of all, and when.
    private struct AskedSearch: Sendable {
        let client: Int
        let number: Int
        let at: Double
    }
    /// The number of the last search of the catalog each client sent. Under the generation's lock.
    private var lastSearches: [Int: Int] = [:]
    private var searchesCounted = 0
    /// How many requests that came of a tap wait for their turn on the search queue. Under the same lock.
    private var tapsWaiting = 0
    /// True while a play sequence holds the Music queue. Guarded by the same lock.
    private var sequenceRunning = false
    /// True while a track is being put next, which holds the Music queue for some seconds as well.
    /// Guarded by the same lock.
    private var puttingNext = false
    /// True while a look at Music waits in the Music queue and has not begun. Guarded by the same lock.
    private var lookWaiting = false
    /// How many commands and choices of the remotes wait in the Music queue. Guarded by the same lock.
    private var commandsWaiting = 0
    /// When a client last said hello, or a command or a choice was last sent to Music. Guarded by
    /// the same lock.
    private var listenerActedAt = -Double.infinity

    /// What was last read of the library and of the playlists asked for, each with when. Read from
    /// the server's queue and written from the Music queue, under the lock.
    private let keptLock = NSLock()
    private var keptLibrary: (value: LibraryIndex, at: Double)?
    private var keptPlaylists: [(value: PlaylistContents, at: Double)] = []
    /// How many playlists are kept: the ones last asked for.
    static let playlistsKept = 8

    /// `musicQueue` is the main queue in the helper, because AppleScript is run on the main thread.
    public init(parts: Parts, server: RemoteServer, serverQueue: DispatchQueue, musicQueue: DispatchQueue) {
        self.parts = parts
        afterASleep = AfterASleep(wake: parts.lastWake())
        station = StationWatch(levelSettlesAfter: parts.levelSettlesAfter)
        self.server = server
        self.serverQueue = serverQueue
        self.musicQueue = musicQueue
        // A call that Music is slow over, or leaves unanswered, is written to the log with what was asked.
        music = TimedMusic(parts.music, clock: Clocks.continuous) { [weak server] call in
            serverQueue.async { server?.log(call.line) }
        }
        var service = MusicService(music: music, pacing: parts.pacing)
        if let straight = parts.straight { service.straight = OnItsQueue(way: straight, queue: upNextQueue) }
        self.service = service
        server.backend = self
    }

    /// Starts the once-a-second look at Music. While no handset is connected only RateCue's status is
    /// looked at, for an error of Music's.
    public func start() {
        let timer = DispatchSource.makeTimerSource(queue: musicQueue)
        timer.schedule(deadline: .now() + 1, repeating: 1)
        timer.setEventHandler { [weak self] in self?.tick() }
        timer.resume()
        self.timer = timer
    }

    // MARK: RemoteBackend, on the server's queue

    public func greet(reply: @escaping ([String: Any]) -> Void) {
        listenerActed()
        // With no client connected the helper does not look at Music, so what it last saw may be
        // hours old. That is told only when it is fresh, or when the Music queue is held by a play
        // sequence and a fresh look would keep the client waiting for the sequence to end.
        let fresh = Clocks.continuous() - lastStateAt <= Self.freshFor
        if fresh || isMusicQueueHeld(), let state = lastStateAsOfNow() {
            reply(state.json)
            queueLook()
            return
        }
        // A fresh look, then, and Music may keep it waiting. Opened again on the Hi-Fi Mac on
        // Dec 21, 2026, Music answered nothing for 66 seconds, each question to it waited its ten,
        // and two clients gave up on a helper that was waiting with them. So the client waits
        // `helloWithin` at most. Then it is told that Music is not answering, and what Music says
        // when it does answer follows as an event.
        let greeting = Greeting(reply)
        greetings.append(greeting)
        serverQueue.asyncAfter(deadline: .now() + parts.helloWithin) { [weak self] in self?.greetWithoutMusic(greeting) }
        // One look serves every client that waits. More would only queue behind it.
        guard !lookQueuedForHello else { return }
        lookQueuedForHello = true
        musicQueue.async {
            let look = self.look()
            self.serverQueue.async {
                self.lookQueuedForHello = false
                self.took(look)
            }
        }
    }

    /// The client has waited `helloWithin` and no look at Music has come back. On the server's queue.
    private func greetWithoutMusic(_ greeting: Greeting) {
        guard !greeting.isAnswered else { return }
        greetings.removeAll { $0 === greeting }
        // The same state a look gives when Music leaves it unanswered.
        let state = StateBuilder.make(music: .failure(.timedOut), rateCue: parts.rateCue(), now: parts.clock())
        greeting.answer(state.json)
        server.log("Music had not answered in \(Self.seconds(parts.helloWithin)) seconds. A client that said hello was told so.")
        // It is how things stand for every client, and what the next look is held against.
        tell(state, greeted: 1)
    }

    /// Keeps `state` as the last one told when it differs from that one, and sends it when there are
    /// clients besides the `greeted`, who have it in their answer to hello. On the server's queue.
    private func tell(_ state: RemoteState, greeted: Int) {
        if let last = lastState, state.looksTheSame(as: last), !placeTold.isOff(by: state.isAhead(of: last) ?? 0) { return }
        placeTold.wasTold()
        if let standstill = state.standstill, standstill != lastState?.standstill { server.log("The remotes are told: \(standstill.text)") }
        lastState = state
        guard clients > greeted else { return }
        // Sent in its turn on this queue, and so after the answers to hello just handed over.
        let event = Messages.event("state", state.json)
        serverQueue.async { self.server.broadcast(event) }
    }

    private static func seconds(_ interval: Double) -> String {
        interval == interval.rounded() ? String(Int(interval)) : String(format: "%.1f", interval)
    }

    public func clientsChanged(count: Int) {
        clients = count
        if count == 0 {
            generationLock.lock()
            lastSearches = [:]
            generationLock.unlock()
        }
    }

    /// The last state told, with the time of now. A handset takes a state's stamp for the helper's time
    /// as it arrives, and works the position out from there. The last change can be minutes old, while
    /// another client has the helper look at Music each second: under the stamp of then, the track
    /// would be where it was then. On the server's queue.
    private func lastStateAsOfNow() -> RemoteState? {
        var state = lastState
        state?.at = parts.clock()
        return state
    }

    public func handle(_ request: Request, id: Int, client: Int, reply: @escaping (String) -> Void) {
        switch request {
        case .hello, .pair, .openPairing, .pairingState, .handsets, .forget:
            // The server answers these itself: they are about who may connect, not about Music.
            reply(Messages.failure(id: id, RemoteError(.badRequest, "That request is not for here.")))
        case .state:
            reply(Messages.reply(id: id, ["state": lastStateAsOfNow()?.json ?? [:]]))
        case let .transport(action):
            let mine = newGeneration()
            // A place in the track comes with no track. It is for the one that the remotes were last told of.
            let told = lastState?.track.flatMap { PictureTiming.databaseID(inRef: $0.artwork) }
            onMusicOrLater(id, reply, command: Self.words(for: action)) {
                // A skip can be what brings Music to a track that it cannot play. Anything else is the
                // remote's own word on what is to be heard.
                if action != .next { self.afterAnError.aRemoteActs(at: self.parts.clock()) }
                if [.play, .playpause, .next, .back, .previous].contains(action) { self.beHeard() }
                // Where Music stands at a track that it does not play, a play is for the music to go on.
                // So is a skip, and Music may stand still at the track after it too.
                let left = [.play, .playpause, .next].contains(action) ? self.standstill.standsAt(Clocks.continuous()) : nil
                if let left, try self.service.stands(at: left) {
                    reply(Messages.reply(id: id, [:]))
                    self.goOn(past: left, generation: mine)
                    return nil
                }
                let pauses = action == .pause || action == .playpause
                let goesOn = [.next, .back, .previous].contains(action)
                // Noted when it is done, and where Music did not answer as well: it may do it all the same.
                defer {
                    if pauses { self.afterAnError.aRemotePauses(at: self.parts.clock()) }
                    if goesOn { self.remotesWentOnAt = Clocks.continuous() }
                }
                // Whoever had Music go to another track a moment ago means that one, told of it or not.
                let isTheirs = Clocks.continuous() - self.remotesWentOnAt < Self.toldWithin
                try self.service.transport(action, inTrack: isTheirs ? nil : told)
                if pauses { self.between.standsStill() }
                self.standstill.aRemoteActs()
                return [:]
            }
        case let .musicVolume(percent):
            onMusic(id, reply, command: "a new volume") { try self.service.setVolume(percent); return [:] }
        case let .addToPlaylist(databaseID, playlistID):
            // Not a new choice: what plays goes on, and this waits its turn as the star does.
            onMusic(id, reply, command: "add to a playlist") {
                var tookItIn: Bool?
                // What was read of the playlist is no longer what Music has, nor what was read of
                // the library when the track went into that first. A refusal may have changed either too.
                defer {
                    self.keep {
                        $0.keptPlaylists.removeAll { $0.value.persistentID == playlistID }
                        if tookItIn != false { $0.keptLibrary = nil }
                    }
                }
                tookItIn = try self.logged(addingTrack: databaseID) {
                    try self.service.addToPlaylist(trackWithDatabaseID: databaseID, playlist: playlistID)
                }
                return tookItIn == true ? ["addedToLibrary": true] : [:]
            }
        case let .favorite(databaseID, on):
            // Not a new choice: what plays goes on. It is sent within five seconds or not at all, as
            // every command is, and the look that follows brings the state with the mark as it stands.
            onMusic(id, reply, command: on ? "favourite on" : "favourite off") {
                try self.service.setFavorite(on, ofTrack: databaseID)
                return [:]
            }
        case let .setRepeat(mode):
            // Not a new choice, as for shuffle: what plays goes on, and this waits its turn.
            onMusic(id, reply, command: "repeat \(mode.rawValue)") { try self.service.setRepeat(mode); return [:] }
        case let .shuffle(on):
            // Not a new choice: a play sequence under way goes on, and this waits its turn behind it.
            onMusic(id, reply, command: on ? "shuffle on" : "shuffle off") { try self.service.setShuffle(on); return [:] }
        case .playlists:
            onMusic(id, reply) { ["playlists": try self.service.playlists().map(\.json)] }
        case let .library(list, scope, offset, limit, fresh):
            fromKept(
                id, reply, fresh: fresh, kept: { self.kept(\.keptLibrary) },
                read: { try self.service.library() },
                keep: { index, at in self.keep { $0.keptLibrary = (index, at) } },
                answer: { ["library": $0.page(list, within: scope, offset: offset, limit: limit).json] }
            )
        case let .playlist(reference, offset, limit, fresh):
            guard case let .playlist(persistentID) = reference else {
                reply(Messages.failure(id: id, RemoteError(.badRequest, "playlist needs the reference of a playlist.")))
                return
            }
            fromKept(
                id, reply, fresh: fresh,
                kept: { self.kept { $0.keptPlaylists.first { $0.value.persistentID == persistentID } } },
                read: { try self.service.playlist(persistentID) },
                keep: { contents, at in
                    self.keep {
                        $0.keptPlaylists.removeAll { $0.value.persistentID == persistentID }
                        $0.keptPlaylists.append((contents, at))
                        if $0.keptPlaylists.count > Self.playlistsKept { $0.keptPlaylists.removeFirst() }
                    }
                },
                answer: { ["playlist": $0.json(offset: offset, limit: limit)] }
            )
        case let .search(text, .library, kind, limit):
            // Found in the index the lists are made from, with the references a list gives. Music is
            // asked only when what was read of it is older than a list may be. Until Dec 25, 2026 it
            // was asked for songs each time, and then for each value of each song found: 4.9 seconds
            // for 40 of them on the Hi-Fi Mac, with every other request waiting behind it.
            let list: LibraryList = switch kind {
            case .songs: .songs
            case .albums: .albums
            case .artists: .artists
            }
            fromKept(
                id, reply, fresh: false, kept: { self.kept(\.keptLibrary) },
                read: { try self.service.library() },
                keep: { index, at in self.keep { $0.keptLibrary = (index, at) } },
                answer: { ["results": $0.search(list, matching: text, limit: limit).map(\.json)] }
            )
        case let .search(text, .catalog, kind, limit):
            let asked = newSearch(of: client)
            searchQueue.async { reply(self.searchCatalog(asked, id: id, text: text, kind: kind, limit: limit)) }
        case let .album(reference):
            tapped {
                guard case let .catalog(albumID, _) = reference else { return }
                switch self.album(albumID) {
                case let .success(album):
                    let tracks = self.lines(album.tracks.map(ResultItem.init(track:)))
                    var listed: [String: Any] = [
                        "title": album.title, "artist": album.artist,
                        "item": ItemReference.catalog(albumID: album.albumID, trackID: nil).json, "tracks": tracks
                    ]
                    // The album's own cover, under the name its tracks have theirs by.
                    if let name = tracks.lazy.compactMap({ $0["artwork"] as? String }).first { listed["artwork"] = name }
                    if let edition = album.edition { listed["edition"] = edition.rawValue }
                    reply(Messages.reply(id: id, ["album": listed]))
                case let .failure(error): reply(Messages.failure(id: id, error))
                }
            }
        case let .artist(reference):
            tapped {
                guard case let .catalogArtist(artistID) = reference else { return }
                switch self.albums(ofArtist: artistID) {
                case let .success(artist):
                    reply(Messages.reply(id: id, ["artist": [
                        "title": artist.name, "item": reference.json,
                        "albums": self.lines(artist.albums.map(ResultItem.init(album:)))
                    ] as [String: Any]]))
                case let .failure(error): reply(Messages.failure(id: id, error))
                }
            }
        case let .play(reference, shuffled):
            let asked = Clocks.continuous()
            let mine = newGeneration()
            reply(Messages.reply(id: id))
            let shuffle: Bool? = shuffled ? true : parts.playTurnsShuffleOff ? false : nil
            play(reference, shuffle: shuffle, request: id, client: client, generation: mine, asked: asked)
        case let .playNext(reference):
            let asked = Clocks.continuous()
            // A play sequence holds the Music queue until it ends, so the request would wait behind
            // it and could be put after a track the sequence then skips past, or run out of its five
            // seconds. It is answered at once, in words for the screen, and asked again when it plays.
            guard !isSequenceRunning() else {
                reply(Messages.failure(id: id, RemoteError(.playFailed, "Music is still starting what was chosen. Ask again when it plays.")))
                return
            }
            // Not a new choice: nothing that plays is touched, and no generation is ended.
            let putNext: (CatalogAlbum?) -> Void = { album in
                self.onMusic(id, reply, command: "play next", asked: asked) {
                    self.setPuttingNext(true)
                    defer { self.setPuttingNext(false) }
                    self.haveTheScreenOn()
                    try self.service.playNext(reference, album: album, country: self.parts.country)
                    return [:]
                }
            }
            if case let .catalog(albumID, _) = reference {
                tapped {
                    switch self.album(albumID, for: "play next", asked: asked) {
                    case let .success(album): putNext(album)
                    case let .failure(error): reply(Messages.failure(id: id, error))
                    }
                }
            } else {
                putNext(nil)
            }
        case let .artwork(ref, size):
            if let albumID = CoverName.albumID(inRef: ref) {
                lineCover(size: size, id: id, reply, known: { $0.address(albumID: albumID) }, find: { try self.searchQueue.sync { try self.askForCover(ofAlbum: albumID) } })
            } else if CoverName.isOfWords(ref) {
                lineCover(size: size, id: id, reply, known: { $0.address(named: ref) }, find: { try self.coverAddress(ofLineNamed: ref) })
            } else {
                picture(ref, size: size, id: id, reply, since: Clocks.continuous(), lastAt: nil)
            }
        case .home:
            homeQueue.async { reply(self.home(id: id)) }
        case let .homeLeave(allow):
            // The server hands this on only from this Mac's own client.
            homeLeave(allow: allow, id: id, reply)
        case .homeCheck:
            // Also only from this Mac's own client. Apple is asked, so it has its turn on the home queue.
            homeQueue.async { reply(self.homeCheck(id: id)) }
        case let .updates(fresh):
            updatesQueue.async { reply(self.updates(fresh: fresh, id: id)) }
        case .upNext:
            upNextQueue.async { reply(self.upNext(id: id)) }
        case let .lyrics(databaseID, ask):
            // Music is asked for nothing, and so this waits for nothing of Music's.
            lyrics.answer(ofTrack: databaseID, ask: ask, id: id, reply)
        case let .musicPairing(open):
            upNextQueue.async { reply(self.musicPairing(open: open, id: id)) }
        case .openMusic:
            openMusic(id: id, reply)
        case let .updatesSwitch(on):
            // The server hands this on only from this Mac's own client.
            updatesSwitch(on: on, id: id, reply)
        case .windowAccess:
            // Read at the Mac, and asks Music nothing. Also only from this Mac's own client.
            reply(Messages.reply(id: id, ["allowed": parts.music.windowAllowed]))
        }
    }

    // MARK: Opening Music, on the server's queue

    /// Answers `openMusic`: has macOS open Music, behind what is in front. It is the one request that
    /// starts Music, and Music is told nothing by it.
    ///
    /// The answer is macOS's word, or that macOS was asked. Music takes seconds more before it
    /// answers anybody, and is looked for at every tick until it does. Nothing here waits for the
    /// Music queue, which the first question to a Music that is starting can hold for ten seconds.
    private func openMusic(id: Int, _ reply: @escaping (String) -> Void) {
        guard let open = parts.openMusic else {
            return reply(Messages.failure(id: id, RemoteError(.musicNotOpened, "This helper has no way to open Music.")))
        }
        // One asking of macOS serves every tap, and every remote, that comes while Music is opened. A
        // Music that macOS opened and a look since did not find is gone again: it fell as it started,
        // or was quit. The remotes are told that it can be opened, and so it is.
        if let under = opening {
            guard under.macOSOpenedIt, lastState?.music.running == false else {
                if under.waiting.isEmpty { reply(Messages.reply(id: id)) } else { opening?.waiting.append((id, reply)) }
                return
            }
            let since = String(format: "%.1f", Clocks.continuous() - under.asked)
            server.log("Music was not there \(since) seconds after a remote asked for it to be opened. A remote asks for it again.")
        }
        let asked = Clocks.continuous()
        opening = Opening(asked: asked, waiting: [(id, reply)])
        openingQueue.async { open { whyNot in self.serverQueue.async { self.macOSOpenedMusic(whyNot: whyNot, asked: asked) } } }
        serverQueue.asyncAfter(deadline: .now() + parts.musicOpenedWithin) {
            // macOS has been asked and has not refused. More than that the answer does not say.
            if self.opening?.asked == asked { self.answerWhoeverAsked() }
        }
    }

    /// macOS has opened Music, asked for it at `asked`, or did not and says why.
    private func macOSOpenedMusic(whyNot: String?, asked: Double) {
        guard opening?.asked == asked else { return }
        if let whyNot {
            server.log("A remote asked for Music to be opened, and macOS did not open it: \(whyNot).")
            answerWhoeverAsked(.musicNotOpened)
            opening = nil
            return
        }
        opening?.macOSOpenedIt = true
        // Music's process is there, and a remote is told so before Music has answered a look: what a
        // look finds that Music leaves unanswered.
        if lastState?.music.running == false {
            tell(StateBuilder.make(music: .failure(.timedOut), rateCue: parts.rateCue(), now: parts.clock()), greeted: 0)
        }
        answerWhoeverAsked()
    }

    private func answerWhoeverAsked(_ error: RemoteError? = nil) {
        let waiting = opening?.waiting ?? []
        opening?.waiting = []
        for (id, reply) in waiting { reply(error.map { Messages.failure(id: id, $0) } ?? Messages.reply(id: id)) }
    }

    /// A look at Music has come back with `state`. It ends the opening when it found a Music that
    /// answers, or when Music has had its time and is not there.
    private func noteTheOpening(_ state: RemoteState) {
        guard let opening else { return }
        let since = Clocks.continuous() - opening.asked
        // The first question to a Music that is starting can go unanswered, and more after it.
        if state.music.running, !state.notices.contains("musicNotAnswering") {
            server.log("Music was seen to answer \(String(format: "%.1f", since)) seconds after a remote asked for it to be opened.")
        } else if !state.music.running, since > parts.musicComesWithin {
            server.log("Music was not there \(Int(since)) seconds after a remote asked for it to be opened.")
        } else {
            return
        }
        // Whoever still waits for macOS's word waits no longer.
        answerWhoeverAsked()
        self.opening = nil
    }

    // MARK: Up Next

    /// Answers `upNext`: what Music has lined up after the track that plays. On the queue Music is
    /// asked for it on.
    ///
    /// Music is asked each time, so that a track put next a moment ago is in the answer when Music
    /// has it. It answers in milliseconds, and its scripting is not asked anything.
    private func upNext(id: Int) -> String {
        let failure: UpNextFailure
        do {
            guard let reader = parts.upNext else { throw UpNextFailure.notInThisHelper }
            let list = try reader.upNext()
            noteUpNext("Music says what it plays next.")
            return Messages.reply(id: id, ["upNext": withCovers(list).json])
        } catch let known as UpNextFailure {
            failure = known
        } catch {
            failure = .noAnswer("an error of the kind \(type(of: error))")
        }
        noteUpNext("What Music plays next was not to be had: \(Self.why(failure)).")
        return Messages.failure(id: id, RemoteError(failure))
    }

    /// Why Music's own Remote service gave nothing, for the helper's log.
    private static func why(_ failure: UpNextFailure) -> String {
        switch failure {
        case .notInThisHelper: "this helper was started with no way to it"
        case .musicNotOpen: "Music is not open"
        case .notPaired: "Music does not know the helper as one of its remotes"
        case let .noAnswer(word): word
        }
    }

    /// Writes a line about Music's list to the log, unless it is the line last written. It never
    /// has what is in the list. On the queue Music is asked for it on.
    private func noteUpNext(_ line: String) {
        guard line != lastUpNextLogged else { return }
        lastUpNextLogged = line
        log(line)
    }

    /// Answers `musicPairing`: how the pairing with Music stands, after it was begun or ended where
    /// `open` says so. On the queue Music is asked for its list on.
    ///
    /// A remote may begin it as well as this Mac. It gives nobody anything by itself: Music takes the
    /// helper when somebody at the Mac types the passcode there, and the helper alone has the key.
    private func musicPairing(open: Bool?, id: Int) -> String {
        if open == true, openMusicPairing == nil {
            guard let make = parts.musicPairing else { return Messages.failure(id: id, RemoteError(UpNextFailure.notInThisHelper)) }
            do {
                let pairing = try pairingWithMusic ?? make()
                pairingWithMusic = pairing
                musicPairings += 1
                musicTookTheHelper = false
                let mine = musicPairings
                try pairing.open { [weak self] given in
                    self?.upNextQueue.async {
                        guard let self else { return }
                        if given {
                            self.tryTheKey(mine, until: Clocks.continuous() + self.parts.musicLetsInWithin)
                        } else {
                            self.musicPairingEnded(mine, added: false)
                        }
                    }
                }
                openMusicPairing = (pairing, Clocks.continuous() + parts.musicPairingOpenFor)
                upNextQueue.asyncAfter(deadline: .now() + parts.musicPairingOpenFor) { [weak self] in self?.musicPairingEnded(mine, added: false) }
                log("A pairing with Music was opened, for \(Int(parts.musicPairingOpenFor)) seconds.")
            } catch {
                log("A pairing with Music could not be opened: \(error)")
                return Messages.failure(id: id, RemoteError(.upNextUnavailable, "The helper could not make itself known to Music."))
            }
        }
        if open == false { musicPairingEnded(musicPairings, added: false) }
        var fields: [String: Any] = ["open": openMusicPairing != nil, "added": musicTookTheHelper]
        if let (pairing, until) = openMusicPairing {
            fields["passcode"] = pairing.passcode
            fields["name"] = pairing.name
            fields["seconds"] = max(0, Int((until - Clocks.continuous()).rounded(.up)))
            // What to do with the passcode, and what not: whoever shows the one shows the other.
            fields["how"] = MusicPairingWords.how(name: pairing.name, passcode: pairing.passcode)
        }
        return Messages.reply(id: id, ["musicPairing": fields])
    }

    /// Somebody typed the right passcode, and Music was given the helper's key. The pairing is over
    /// once Music lets the helper in by it. That is tried here, so that whoever reads that the helper
    /// was added can ask for the list at once, and so that it is not said of a Music that did not
    /// keep the key. Until then the pairing stays as it is: Music drops the key of a remote that is
    /// gone before it has looked at it. On the queue Music is asked for its list on.
    private func tryTheKey(_ number: Int, until: Double) {
        guard number == musicPairings, openMusicPairing != nil else { return }
        do {
            _ = try parts.upNext?.upNext()
            musicPairingEnded(number, added: true)
        } catch {
            let failure = error as? UpNextFailure
            // A Music that is not open any more has quit over it, as Music 1.7.3 does when its OK is
            // pressed with a key. There is nothing to wait for. What it stored before it quit it
            // keeps, and that is seen when it is opened again.
            if failure == .musicNotOpen {
                musicPairingEnded(number, added: false, why: "Music was given the helper's key and is not open any more. Whether it kept the key is seen when it is opened again.")
                return
            }
            guard Clocks.continuous() >= until else {
                upNextQueue.asyncAfter(deadline: .now() + 0.25) { [weak self] in self?.tryTheKey(number, until: until) }
                return
            }
            // A Music that lets the helper in and gives no list has the key all the same. Asked for
            // the list, the helper says what is wrong.
            musicPairingEnded(number, added: failure != .notPaired)
        }
    }

    /// The pairing of this number is over, when it is the one that is open. `why` is for the log,
    /// where there is more to say than whether Music has the helper. On the queue Music is asked
    /// for its list on.
    private func musicPairingEnded(_ number: Int, added: Bool, why: String? = nil) {
        guard number == musicPairings, let (pairing, _) = openMusicPairing else { return }
        openMusicPairing = nil
        musicTookTheHelper = added
        pairing.close()
        log(why ?? (added ? "Music took the helper for one of its remotes." : "The pairing with Music ended, and Music does not have the helper from it."))
    }

    /// The list with a name for the cover of each line that can have one. Nobody is asked for a cover
    /// here: a handset asks for those of the lines it shows, and they are looked for then. On the
    /// queue Music is asked for its list on.
    private func withCovers(_ list: UpNext) -> UpNext {
        guard parts.covers != nil else { return list }
        let library = numbersOfTheLibrary(for: list)
        var list = list
        coverLock.lock()
        defer { coverLock.unlock() }
        for index in list.lines.indices { list.lines[index].artwork = coverName(of: list.lines[index], library) }
        return list
    }

    /// The name of a line's cover. It is made of the album's number where the helper has that: from
    /// an album it looked up, or for a track of the library from Music. A track of Apple Music's
    /// catalog otherwise has one made of the artist and the album, and those are kept to look for the
    /// cover by. A track of the library with no number has none, and neither has any that may be the
    /// library's: one Music does not place, and all of them as long as Music has not said what is in
    /// the library. No word of what may be the listener's own goes to Apple. Under the cover lock.
    private func coverName(of line: UpNext.Line, _ library: LibraryNumbers?) -> String? {
        if !line.album.isEmpty, let albumID = knownCovers.albumID(title: line.title, album: line.album) { return CoverName.name(albumID: albumID) }
        if let albumID = library?.albumID(of: line) {
            want(album: albumID)
            return CoverName.name(albumID: albumID)
        }
        guard line.origin == .catalog, let library, !library.has(line), let name = CoverName.name(artist: line.artist, album: line.album) else { return nil }
        if linesNamed[name] == nil {
            linesNamed[name] = NamedLine(track: TrackInfo(title: line.title, artist: line.artist, album: line.album, duration: line.duration, databaseID: 0))
            linesNamedInOrder.append(name)
            if linesNamedInOrder.count > Self.linesNamedKept { linesNamed[linesNamedInOrder.removeFirst()] = nil }
        }
        return name
    }

    /// The numbers the library's albums have in Apple's store, for the lines of a list. Music gives
    /// them for the whole library at once, so they are kept, and asked for again when they are old,
    /// or when the list has a track of the library that was not there at the last asking. One that
    /// Music did not list then, as it may be with a video, is not asked for again. A library with no
    /// track in it may be one that Music has yet to read, so that is not kept. Nil where Music gave
    /// none, or has yet to. On the queue Music is asked for its list on.
    private func numbersOfTheLibrary(for list: UpNext) -> LibraryNumbers? {
        takeLibraryNumbers(within: 0)
        let now = Clocks.continuous()
        let areGood = libraryNumbers.map { known in
            known.value.tracks > 0 && now - known.at < parts.libraryNumbersKeptFor && list.lines.allSatisfy { line in
                known.value.lists(line) || known.askedFor.contains { $0.origin == line.origin && $0.title == line.title }
            }
        } ?? false
        let pause = parts.libraryNumbersNotAskedAgainFor * Double(1 << min(max(0, libraryAskingsInVain - 1), 6))
        let isLeftAlone = libraryNumbersAskedAt.map { now - $0 < pause } ?? false
        guard !areGood, !isLeftAlone, libraryAsking == nil, !list.lines.isEmpty, let reader = parts.libraryNumbers else { return libraryNumbers?.value }
        libraryNumbersAskedAt = now
        // What Music did not list before is not asked for again on account of another list either.
        let unlisted = libraryNumbers.map { known in known.askedFor.filter { !known.value.lists($0) } } ?? []
        let asking = LibraryAsking(at: now, lines: list.lines + unlisted.suffix(Self.unlistedKept))
        libraryAsking = asking
        libraryQueue.async { asking.end(with: Result { try reader.libraryNumbers() }) }
        takeLibraryNumbers(within: parts.libraryNumbersWaitedFor)
        return libraryNumbers?.value
    }

    /// Takes what came of the asking that is under way, and waits so many seconds for it. On the queue
    /// Music is asked for its list on.
    private func takeLibraryNumbers(within seconds: Double) {
        guard let asking = libraryAsking, let result = asking.result(within: seconds) else { return }
        libraryAsking = nil
        let said: String
        switch result {
        case let .success(numbers):
            libraryAskingsInVain = 0
            libraryNumbers = (numbers, asking.at, asking.lines)
            said = "Music gave the numbers in Apple's store of \(numbers.numbered) of the library's \(numbers.tracks) tracks, for their covers."
        case let .failure(error):
            libraryAskingsInVain += 1
            said = "The numbers of the library's tracks in Apple's store were not to be had: \(Self.why(error as? UpNextFailure ?? .noAnswer("an error of the kind \(type(of: error))")))."
        }
        if said != lastNumbersLogged { log(said) }
        lastNumbersLogged = said
    }

    /// One asking for the numbers of the library's albums. It is made on one queue and taken on another.
    private final class LibraryAsking {
        let at: Double
        /// The list they were asked for.
        let lines: [UpNext.Line]
        private let hasEnded = DispatchSemaphore(value: 0)
        private var result: Result<LibraryNumbers, any Error>?

        init(at: Double, lines: [UpNext.Line]) {
            self.at = at
            self.lines = lines
        }

        /// Once.
        func end(with result: Result<LibraryNumbers, any Error>) {
            self.result = result
            hasEnded.signal()
        }

        /// What came of it, or nil when it has not ended within so many seconds. Given once.
        func result(within seconds: Double) -> Result<LibraryNumbers, any Error>? {
            hasEnded.wait(timeout: .now() + seconds) == .success ? result : nil
        }
    }

    // MARK: The check for updates

    /// Answers `updates`. On the updates queue.
    ///
    /// The releases are asked for only while the check is turned on at the Mac, and then no more
    /// often than `updatesKeptFor`, or `updatesFreshAfter` for a request that says to look now:
    /// what was found answers every handset until then. Nothing is looked at by a clock, and
    /// nothing is fetched or installed: the answer says which release is the newest.
    private func updates(fresh: Bool, id: Int) -> String {
        guard let looker = parts.releases else { return noUpdates(id, .notInThisHelper) }
        guard parts.updatesAreOn() else {
            keptUpdates = nil
            return noUpdates(id, .turnedOff)
        }
        let now = Clocks.continuous()
        if let kept = keptUpdates, now - kept.at <= (fresh ? parts.updatesFreshAfter : parts.updatesKeptFor) {
            return Messages.reply(id: id, ["updates": kept.value.json])
        }
        if let failed = updatesFailed, now < failed.until {
            return Messages.failure(id: id, failed.error)
        }
        do {
            let list = try looker.releases()
            let answer = UpdatesAnswer(
                lookedAt: parts.clock(), installed: parts.installed,
                newestHelper: Releases.newest(.helper, among: list), newestApp: Releases.newest(.app, among: list)
            )
            keptUpdates = (answer, Clocks.continuous())
            updatesFailed = nil
            let helper = answer.newestHelper.map { "the newest helper is \($0.version)" + (answer.aNewerHelperIsOut ? ", which is newer than this one" : "") }
                ?? "no helper is released"
            let app = answer.newestApp.map { "the newest app is \($0.version)" } ?? "no app is released"
            noteUpdates("The releases were looked at: \(helper), and \(app).")
            return Messages.reply(id: id, ["updates": answer.json])
        } catch let failure as UpdatesFailure {
            var wait = parts.updatesNotAskedAgainFor
            if case let .limited(retryAfter) = failure { wait = max(wait, Double(retryAfter ?? 3_600)) }
            updatesFailed = (RemoteError(failure), Clocks.continuous() + wait)
            return noUpdates(id, failure)
        } catch {
            let failure = UpdatesFailure.noAnswer("an error of the kind \(type(of: error))")
            updatesFailed = (RemoteError(failure), Clocks.continuous() + parts.updatesNotAskedAgainFor)
            return noUpdates(id, failure)
        }
    }

    /// What is answered when there is nothing to say of the releases, with why written to the log.
    /// On the updates queue.
    private func noUpdates(_ id: Int, _ failure: UpdatesFailure) -> String {
        let why = switch failure {
        case .turnedOff: "the check is turned off at the Mac"
        case .notInThisHelper: "this helper was started with no way to them"
        case let .limited(retryAfter): "they were asked for too often from this network" + (retryAfter.map { ", and can be again in \($0) seconds" } ?? "")
        case let .noAnswer(word): "the place did not answer (\(word))"
        case .unreadable: "what came was no list of releases"
        }
        noteUpdates("The releases were not looked at: \(why).")
        return Messages.failure(id: id, RemoteError(failure))
    }

    /// Writes a line about the check to the log, unless it is the line last written. On the updates queue.
    private func noteUpdates(_ line: String) {
        guard line != lastUpdatesLogged else { return }
        lastUpdatesLogged = line
        log(line)
    }

    /// Answers `updatesSwitch`: whether the check is turned on at the Mac. With `on` it is turned
    /// on or off first, and what was chosen is kept. On the server's queue.
    private func updatesSwitch(on: Bool?, id: Int, _ reply: @escaping (String) -> Void) {
        var standing = parts.updatesAreOn()
        if let on, on != standing {
            do {
                try parts.keepUpdatesOn(on)
            } catch {
                reply(Messages.failure(id: id, RemoteError(.updatesUnavailable, "What was chosen for the check for updates could not be kept: \(error.localizedDescription)")))
                return
            }
            standing = on
            log(on ? "The check for updates was turned on at the Mac." : "The check for updates was turned off at the Mac.")
            // Turned off, what was found is let go. Turned on, what failed is asked afresh.
            updatesQueue.async {
                self.keptUpdates = nil
                self.updatesFailed = nil
            }
        }
        reply(Messages.reply(id: id, ["on": standing]))
    }

    // MARK: Apple Music's Home

    /// Answers `home`. On the home queue.
    ///
    /// The stations kept at the Mac come first, and take nothing of Apple. With one kept there is a
    /// Home whatever Apple says, and why Apple's part of it is missing goes beside it as a note.
    /// With none kept, a refusal is the answer.
    private func home(id: Int) -> String {
        let own = HomeBuilder.own(parts.stations())
        switch applesHome() {
        case var .success(listing):
            if let own { listing.sections.insert(own, at: 0) }
            return Messages.reply(id: id, ["home": listing.json])
        case let .failure(failure):
            guard let own else { return noHome(id, failure) }
            // How many stations, and neither their names nor Apple Music's names for them.
            noteHome("Home was given with what is kept at the Mac alone, \(own.lines.count) station\(own.lines.count == 1 ? "" : "s"): \(Self.why(failure)).")
            return Messages.reply(id: id, ["home": HomeListing(sections: [own], note: failure.note).json])
        }
    }

    /// Apple Music's part of Home, or why there is none. On the home queue.
    ///
    /// Apple is asked only when Home has been turned on at the Mac and macOS lets the helper use
    /// Apple Music, and then no more often than `homeKeptFor`: what it gave answers every handset
    /// until then. Music is not asked, so Home is given with Music closed.
    private func applesHome() -> Result<HomeListing, HomeFailure> {
        guard let provider = parts.home else { return .failure(.notInThisHelper) }
        // The helper's own switch comes first, and macOS's leave after it. Both are read at the Mac
        // and send nothing. They are read each time, so that what was allowed a moment ago is
        // found, and what was taken away ends what was kept.
        guard parts.homeIsOn() else {
            keptHome = nil
            return .failure(.turnedOff)
        }
        let leave = provider.leave()
        guard leave == .allowed else {
            keptHome = nil
            return .failure(.leave(leave))
        }
        let now = Clocks.continuous()
        if let kept = keptHome, now - kept.at <= parts.homeKeptFor { return .success(kept.value) }
        if let failed = homeFailed, now - failed.at <= parts.homeNotAskedAgainFor { return .failure(failed.failure) }
        let failure: HomeFailure
        do {
            let listing = HomeBuilder.listing(from: try provider.recommendations(), onlyWhatPlays: parts.homeGivesOnlyWhatPlays)
            keptHome = (listing, Clocks.continuous())
            homeFailed = nil
            // Counts only. What Apple Music picked for the listener is not written anywhere.
            noteHome("Apple Music gave Home: \(listing.sections.count) sections, \(listing.lines) lines, \(listing.offered) of them to choose.")
            return .success(listing)
        } catch let known as HomeFailure {
            failure = known
        } catch {
            failure = .noAnswer("an error of the kind \(type(of: error))")
        }
        homeFailed = (failure, Clocks.continuous())
        return .failure(failure)
    }

    /// Answers `homeCheck`: whether Apple knows the helper, asked of Apple now. With Home off, or
    /// without macOS's leave, Apple is not asked, as for `home`. An answer that Apple knows the
    /// helper lets the next `home` ask at once. On the home queue.
    private func homeCheck(id: Int) -> String {
        guard let provider = parts.home else { return noHome(id, .notInThisHelper) }
        guard parts.homeIsOn() else { return noHome(id, .turnedOff) }
        do {
            try provider.knownToApple()
            homeFailed = nil
            noteHome("Apple knows the helper.")
            return Messages.reply(id: id, ["known": true])
        } catch let failure as HomeFailure {
            return noHome(id, failure)
        } catch {
            return noHome(id, .noAnswer("an error of the kind \(type(of: error))"))
        }
    }

    /// What a handset is told when there is no Home to give, with why written to the log. On the
    /// home queue.
    private func noHome(_ id: Int, _ failure: HomeFailure) -> String {
        noteHome("No Home was given: \(Self.why(failure)).")
        return Messages.failure(id: id, RemoteError(failure))
    }

    /// Writes a line about Home to the log, unless it is the line last written. On the home queue.
    private func noteHome(_ line: String) {
        guard line != lastHomeLogged else { return }
        lastHomeLogged = line
        log(line)
    }

    private static func why(_ failure: HomeFailure) -> String {
        switch failure {
        case .turnedOff: "it is not turned on at the Mac"
        case .leave(.notAsked): "macOS has not said whether the helper may use Apple Music"
        case .leave(.refused): "macOS has not let the helper use Apple Music"
        case .leave(.restricted): "this Mac lets no program use Apple Music"
        case .leave(.allowed): "Apple Music gave none"
        case .notSignedIn: "Music is signed in to no account"
        case .privacyNoticeNotAgreed: "Apple Music's privacy notice is not agreed to"
        case .developerNotKnown: "Apple does not know the helper, and gave it nothing to say which developer asks"
        case .accountRefused: "Apple refused the account, or it has no subscription"
        case .notInThisHelper: "this helper was started with no way to it"
        case let .noAnswer(word): word
        }
    }

    /// Answers `homeLeave`: whether Home is turned on at the Mac, where macOS's leave stands, and
    /// whether macOS is asking now. With `allow` it is turned on or off first, and what was chosen
    /// is kept. Turned on with macOS not yet asked, macOS is set to ask. The answer does not wait
    /// for the person at the Mac: whoever asked looks again. On the server's queue.
    private func homeLeave(allow: Bool?, id: Int, _ reply: @escaping (String) -> Void) {
        guard let provider = parts.home else {
            reply(Messages.failure(id: id, RemoteError(HomeFailure.notInThisHelper)))
            return
        }
        var on = parts.homeIsOn()
        if let allow, allow != on {
            do {
                try parts.keepHomeOn(allow)
            } catch {
                reply(Messages.failure(id: id, RemoteError(.homeUnavailable, "What was chosen for Apple Music's Home could not be kept: \(error.localizedDescription)")))
                return
            }
            on = allow
            log(allow ? "Apple Music's Home was turned on at the Mac." : "Apple Music's Home was turned off at the Mac.")
            // Turned off, what Apple gave is let go. Turned on, what was refused is asked afresh.
            homeQueue.async {
                self.keptHome = nil
                self.homeFailed = nil
            }
        }
        let leave = provider.leave()
        leaveLock.lock()
        let begin = allow == true && leave == .notAsked && !askingLeave
        if begin { askingLeave = true }
        // A question that has been answered is no longer being asked, whatever the flag still says.
        let asking = askingLeave && leave == .notAsked
        leaveLock.unlock()
        if begin {
            log("macOS was set to ask, at the Mac, whether the helper may use Apple Music.")
            DispatchQueue.global(qos: .userInitiated).async {
                let answered = provider.askLeave()
                self.leaveLock.lock()
                self.askingLeave = false
                self.leaveLock.unlock()
                self.log("macOS's leave for the helper to use Apple Music: \(answered.rawValue).")
                self.homeQueue.async { self.homeFailed = nil }
            }
        }
        reply(Messages.reply(id: id, ["on": on, "leave": leave.rawValue, "asking": asking]))
    }

    // MARK: The picture

    /// Added to the wait for a track to be far enough in, so that the look after it finds it so.
    static let pictureSlack = 0.3

    /// Answers a request for the picture of the track `ref` names. From any queue.
    ///
    /// Music is looked at first, and asked for the picture only when the track is the one named,
    /// is `pictureAfter` seconds in and is not about to end. `PictureTiming` has why. A handset
    /// asks for a new track's picture the moment the state names it, so a request that comes too
    /// soon is kept and has its turn again when the track is far enough in. It is kept while the
    /// track goes on playing, and no longer than `pictureKeptFor` from `since`, when it came.
    /// `lastAt` is how far in the track was when the request was last kept.
    ///
    /// A track of the library that streams from the account's cloud library is given longer,
    /// `pictureAfterFromTheCloud`, and Music is asked for nothing of it while it does not play, nor
    /// for `pictureQuietFor` after a hello or a command. For any track of the library the last
    /// picture Music gave of it is kept. For `pictureGoodFor` it is the answer to every request, so
    /// that Music is asked once for a track, and after that it is the answer where Music is not to
    /// be asked.
    ///
    /// A command that waits in the queue has its turn before Music is asked for any picture.
    ///
    /// A track of the cloud library has its album's cover from Apple, at once, where Music has given the
    /// number the album has in Apple's store. The scripting is then not asked for its picture at all.
    ///
    /// For a track of the catalog Music's scripting is not asked, since what it gives can be the
    /// picture of the track before. Such a track has its cover from Apple, and where that is not to
    /// be had, the picture Music's own Remote service gives, or none.
    ///
    /// The client is told "There is no picture for that." whatever the reason. The helper's log has
    /// the reason, once for each track and reason, since a handset asks again while it has no picture.
    private func picture(
        _ ref: String, size: Int, id: Int, _ reply: @escaping (String) -> Void, since: Double, lastAt: Double?, lookedFor: Bool = false
    ) {
        onMusicOrLater(id, reply) {
            let now = try self.music.nowPlaying()
            self.noteWhatPlays(now)
            guard let track = now.track, PictureTiming.databaseID(inRef: ref) == track.databaseID else {
                throw self.noPicture(ref, "Music is on another track, or on none")
            }
            // The cover at an address of Apple's image host, for the answer.
            let fromApple: (String) -> Void = { address in
                self.playingCoverQueue.async {
                    do {
                        let jpeg = try self.cover(at: address, side: size)
                        reply(Messages.reply(id: id, ["mime": "image/jpeg", "data": jpeg.base64EncodedString()]))
                    } catch {
                        let why = "Apple's image host gave no cover for it: \(Self.words(for: error)). Music is not asked for the picture of such a track"
                        self.musicQueue.async { reply(Messages.failure(id: id, self.noPicture(ref, why))) }
                    }
                }
            }
            // A track of the catalog whose cover Apple's search service named has it from Apple's
            // image host, at once, and Music is not asked. For a track that was put next, Music
            // gives the cover of the track that played when it was put next, and goes on giving
            // that one whenever the track plays: seen on Dec 24, 2026 at both Macs.
            if let address = self.coverAddress(for: track) {
                fromApple(address)
                return nil
            }
            // A track of the catalog that this helper never looked up: it was put next before the
            // helper was started again, or it was chosen at the Mac. Apple's search service is
            // asked for it by its words, once, and Music's Remote service when that finds no cover.
            if !lookedFor, self.isToBeLookedFor(track) {
                self.searchQueue.async {
                    if let address = self.coverAddressByItsWords(for: track) {
                        fromApple(address)
                    } else {
                        self.musicQueue.async {
                            self.picture(ref, size: size, id: id, reply, since: since, lastAt: lastAt, lookedFor: true)
                        }
                    }
                }
                return nil
            }
            let position = now.position ?? 0
            let whereItIs = String(format: "%.1f seconds in", position)
            let fromTheCloud = track.fromTheCloud == true
            // What Music gave of the track before: the answer while it is good, and after that where
            // Music is not to be asked now.
            let kept = self.musicsPicture(of: track)
            let before = kept.flatMap { Self.picture($0.data, of: size) }.map { ["mime": "image/jpeg", "data": $0.base64EncodedString()] }
            if let kept, let before, Clocks.continuous() - kept.at < self.parts.pictureGoodFor { return before }
            // A track of the cloud library has its album's cover from Apple, by the album's number, and
            // Music's scripting is not asked for its picture: that is the kind of track Music has
            // stopped answering everybody over. Where that gives no cover, it is asked as before.
            if fromTheCloud, !track.fromCatalog, !lookedFor, self.parts.covers != nil, self.parts.libraryNumbers != nil {
                self.coverByItsNumber(of: track, size: size) { jpeg in
                    if let jpeg {
                        reply(Messages.reply(id: id, ["mime": "image/jpeg", "data": jpeg.base64EncodedString()]))
                    } else {
                        self.musicQueue.async {
                            self.picture(ref, size: size, id: id, reply, since: since, lastAt: lastAt, lookedFor: true)
                        }
                    }
                }
                return nil
            }
            if let stopped = self.stoppedOver, stopped.databaseID == track.databaseID,
               Clocks.continuous() - stopped.at < self.parts.pictureNotAskedAgainFor {
                if let before { return before }
                throw self.noPicture(ref, "Music stopped answering when it was last asked for it")
            }
            if fromTheCloud, now.state != .playing {
                if let before { return before }
                throw self.noPicture(ref, "its track is \(now.state.rawValue), and is one of the cloud library's, which Music is asked about only while they play")
            }
            switch PictureTiming.verdict(
                position: now.position, duration: track.duration,
                after: fromTheCloud ? self.parts.pictureAfterFromTheCloud : self.parts.pictureAfter,
                playedFor: self.underWay.map { Clocks.continuous() - $0.since },
                quietFor: fromTheCloud ? self.lastActOfTheListener() + self.parts.pictureQuietFor - Clocks.continuous() : 0
            ) {
            case .ask where self.doesACommandWait():
                if let before { return before }
                guard Clocks.continuous() - since <= self.parts.pictureKeptFor else {
                    throw self.noPicture(ref, "commands went before it for as long as a request is kept")
                }
                self.musicQueue.async { self.picture(ref, size: size, id: id, reply, since: since, lastAt: lastAt, lookedFor: lookedFor) }
                return nil
            case .ask where track.fromCatalog && self.parts.covers != nil:
                self.upNextQueue.async { self.pictureFromMusicsRemoteService(of: track, ref, size: size, id: id, reply) }
                return nil
            case .ask:
                let answer: PictureTiming.Answer
                do {
                    answer = try self.music.timed("the picture", { try self.parts.artwork(track.databaseID) })
                } catch MusicError.timedOut {
                    self.stoppedOver = (track.databaseID, Clocks.continuous())
                    throw MusicError.timedOut
                }
                switch answer {
                case let .picture(data):
                    // Kept in the largest size, so that a handset that asks for another size next is
                    // no reason to ask Music again.
                    guard let largest = ArtworkScaler.jpeg(from: data, side: Wire.pictureSizes.upperBound),
                          let jpeg = Self.picture(largest, of: size) else {
                        throw self.noPicture(ref, "what Music gave, \(data.count) bytes, could not be read as a picture")
                    }
                    self.keep(musicsPicture: largest, of: track)
                    return ["mime": "image/jpeg", "data": jpeg.base64EncodedString()]
                case .none: throw self.noPicture(ref, "Music has none for it")
                case .otherTrack: throw self.noPicture(ref, "Music went on to another track as it was asked")
                case let .failed(number): throw self.noPicture(ref, "Music answered with its error \(number)")
                }
            case let .wait(seconds):
                if let before { return before }
                let wait = seconds + Self.pictureSlack
                // A track that is not moving comes no further in, however long the request is kept.
                guard now.state == .playing else {
                    throw self.noPicture(ref, "its track is \(now.state.rawValue), \(whereItIs), and Music is not asked that soon")
                }
                guard position > lastAt ?? -1 else {
                    throw self.noPicture(ref, "its track has stayed \(whereItIs), and Music is not asked that soon")
                }
                guard Clocks.continuous() - since + wait <= self.parts.pictureKeptFor else {
                    throw self.noPicture(ref, "its track is \(whereItIs), and the request would have waited too long")
                }
                // By then Music may have given the album's number, so that is looked for once more.
                let isStillLookedFor = lookedFor && !fromTheCloud
                self.musicQueue.asyncAfter(deadline: .now() + wait) {
                    self.picture(ref, size: size, id: id, reply, since: since, lastAt: position, lookedFor: isStillLookedFor)
                }
                return nil
            case .ending:
                if let before { return before }
                throw self.noPicture(ref, "its track is about to end")
            }
        }
    }

    /// The cover of a playing track of the cloud library, by the number its album has in Apple's store.
    /// Music's own Remote service gives that number, and Apple's search service the address of the
    /// album's cover: the number is all that goes there. It waits for the searches under way, and
    /// behind no list's covers. `done` has nil where Music gave no number or was late with it, and
    /// where Apple gave no cover. From any queue.
    private func coverByItsNumber(of track: TrackInfo, size: Int, _ done: @escaping (Data?) -> Void) {
        let end: (Data?, String) -> Void = { jpeg, said in
            self.musicQueue.async {
                // Once for each track and finding: a handset asks up to three times for a picture.
                let line = "The cover of track-\(track.databaseID) \(said)."
                if line != self.lastCoverByNumber { self.log(line) }
                self.lastCoverByNumber = line
            }
            done(jpeg)
        }
        let asBefore = "Music is asked for its picture"
        upNextQueue.async {
            let line = LibraryNumbers.line(ofTheLibrary: track)
            guard let albumID = self.numbersOfTheLibrary(for: UpNext(lines: [line]))?.albumID(of: line) else {
                return end(nil, "has no number to ask Apple for it by. \(asBefore)")
            }
            let fetch: (String) -> Void = { address in
                self.playingCoverQueue.async {
                    do {
                        end(try self.cover(at: address, side: size), "came from Apple, by the number of its album. Music was not asked for its picture")
                    } catch {
                        end(nil, "did not come from Apple's image host: \(Self.words(for: error)). \(asBefore)")
                    }
                }
            }
            let known = { self.underCoverLock { self.knownCovers.address(albumID: albumID) } }
            if let address = known() { return fetch(address) }
            self.searchQueue.async {
                // One that waited behind another for the same track finds its answer here.
                if let address = known() ?? (try? self.askForCover(ofAlbum: albumID)) { return fetch(address) }
                end(nil, "was not named by Apple's search service, asked by the number of its album. \(asBefore)")
            }
        }
    }

    /// Answers a request for the picture of `track`, which plays, with the one Music's own Remote
    /// service gives. Nothing of it is kept: a handset asks a second and a third time in the track's
    /// first seconds, and a picture that was wrong the first time is mended by that. On the queue
    /// that service is asked on.
    private func pictureFromMusicsRemoteService(of track: TrackInfo, _ ref: String, size: Int, id: Int, _ reply: @escaping (String) -> Void) {
        let why: String
        do {
            guard let reader = parts.playingPicture else { throw UpNextFailure.notInThisHelper }
            switch try reader.playingPicture(of: track) {
            case let .picture(data):
                if let jpeg = ArtworkScaler.jpeg(from: data, side: size) {
                    reply(Messages.reply(id: id, ["mime": "image/jpeg", "data": jpeg.base64EncodedString()]))
                    return
                }
                why = "what came, \(data.count) bytes, could not be read as a picture"
            case .none: why = "it has none"
            case .otherTrack: why = "it was on another track as it was asked"
            case let .failed(status): why = "it answered \(status)"
            }
        } catch {
            why = Self.why(error as? UpNextFailure ?? .noAnswer("an error of the kind \(type(of: error))"))
        }
        musicQueue.async {
            let reason = "Apple's search service gave no cover for it, and Music's Remote service no picture: \(why)"
            reply(Messages.failure(id: id, self.noPicture(ref, reason)))
        }
    }

    /// Keeps, from a look at Music, since when the track that plays has played without a break. On
    /// the Music queue.
    ///
    /// A track the look before did not find playing has begun since that look, or was taken up
    /// again. Its position says no more than how far from its start it is: a track that was moved
    /// along has a position far in, and so has one that stood paused there. So a track found
    /// elsewhere than where it would be had it played on counts from now.
    ///
    /// Music is not looked at while no client is connected. A track that began meanwhile counts from
    /// where it began by its position, since nothing else is known of it.
    private func noteWhatPlays(_ now: NowPlaying) {
        let at = Clocks.continuous()
        let before = lookedAt
        lookedAt = at
        guard now.state == .playing, let track = now.track else {
            underWay = nil
            return
        }
        let position = now.position ?? 0
        var since = max(at - position, before ?? -.infinity)
        if let going = underWay, going.databaseID == track.databaseID, let before {
            let wentOn = abs(position - (going.position + at - before)) <= Self.brokenOffBy
            since = wentOn ? going.since : at
        }
        underWay = (track.databaseID, since, position)
    }

    private static func pictureKey(_ track: TrackInfo) -> String {
        "\(track.databaseID)|\(track.title)|\(track.album)"
    }

    /// The last picture Music gave of a track of the library. On the Music queue.
    private func musicsPicture(of track: TrackInfo) -> KeptPictures.Picture? {
        guard !track.fromCatalog else { return nil }
        return musicsPictures.picture(Self.pictureKey(track), side: Wire.pictureSizes.upperBound)
    }

    /// Keeps a picture Music gave, in the largest size, for a track of the library. For a track of
    /// the catalog Music's picture can be another track's, and is not kept. On the Music queue.
    private func keep(musicsPicture largest: Data, of track: TrackInfo) {
        guard !track.fromCatalog else { return }
        musicsPictures.keep(largest, key: Self.pictureKey(track), side: Wire.pictureSizes.upperBound, at: Clocks.continuous())
    }

    /// A picture that is in the largest size, in the size a handset asks for.
    private static func picture(_ largest: Data, of size: Int) -> Data? {
        size >= Wire.pictureSizes.upperBound ? largest : ArtworkScaler.jpeg(from: largest, side: size)
    }

    /// The last picture not given that the log has, by its track and the reason. On the Music queue.
    private var lastPictureNotGiven = ""
    /// The last thing the log has about a cover looked for by its album's number. On the Music queue.
    private var lastCoverByNumber = ""

    /// What a client is told when there is no picture to give, with `why` written to the log. On
    /// the Music queue.
    private func noPicture(_ ref: String, _ why: String) -> RemoteError {
        // Numbers are left out of what is compared, so that a track asked about again a few
        // seconds further in is not written again.
        let mark = ref + "|" + why.filter { !$0.isNumber }
        if mark != lastPictureNotGiven {
            lastPictureNotGiven = mark
            // The name is the client's own text. It is written only when it is a track's.
            let name = PictureTiming.databaseID(inRef: ref).map { "track-\($0)" } ?? "a name that is no track's"
            log("No picture was given for \(name): \(why).")
        }
        return RemoteError(.badRequest, "There is no picture for that.")
    }

    // MARK: Playing

    /// A remote starts music: on a Mac that has slept since music was last heard, macOS is told that a user is
    /// active. Without that the music may be silent. On the Music queue, before Music is told.
    private func beHeard() {
        guard let say = parts.saySomebodyIsThere, afterASleep.mayBeSilent(wake: parts.lastWake()) else { return }
        log(say()
            ? "The Mac has slept since music was last heard. A remote starts music, so macOS was told that a user is active."
            : "The Mac has slept since music was last heard, and macOS did not take the word that a user is active. The music may be silent.")
    }

    /// A remote puts a track next, which goes by Music's window. With the Mac's screen asleep Music does not bring
    /// the track up there, so macOS is told that a user is active, which turns the screen on. Seen on a Mac mini
    /// with macOS 27.3.1 on Jan 1, 2027: no track came up with the screen asleep, and each did once it was woken.
    /// It is said each time: with the screen on it changes nothing but when the screen goes off again.
    /// On the Music queue, before Music is told.
    private func haveTheScreenOn() {
        guard let say = parts.saySomebodyIsThere, !say() else { return }
        log("macOS did not take the word that a user is active. With the Mac's screen asleep a track cannot be put next.")
    }

    /// What Music's own Remote service is asked in the middle of a play sequence, on the queue that
    /// service is asked on. The sequence waits for the answer. Nothing on that queue waits for the
    /// queue of a play sequence, so the two cannot come to wait for each other.
    private struct OnItsQueue: LinedUpPlaying {
        let way: any LinedUpPlaying
        let queue: DispatchQueue

        func canPlayFurtherOn() -> Bool { queue.sync { way.canPlayFurtherOn() } }
        func play(furtherOnBy places: Int) throws -> Bool { try queue.sync { try way.play(furtherOnBy: places) } }
    }

    private func play(_ reference: ItemReference, shuffle: Bool?, request: Int, client: Int, generation mine: Int, asked: Double) {
        let send: (String) -> Void = { text in self.serverQueue.async { self.server.send(text, to: client) } }
        let failed: (RemoteError) -> Void = { error in
            send(Messages.playEvent(request: request, stage: .failed(.musicDidNotStart), reason: error))
        }
        let replaced = RemoteError(.replaced, "Another choice took this one's place.")
        let onMusic: (CatalogAlbum?) -> Void = { album in
            let queued = Clocks.continuous()
            self.commandWaits()
            self.musicQueue.async {
                self.commandHasItsTurn()
                defer { self.listenerActed() }
                guard self.currentGeneration() == mine else {
                    failed(replaced)
                    return
                }
                if let refusal = self.refusal(of: "a choice", asked: asked, queued: queued) {
                    failed(refusal)
                    self.queueLook()
                    return
                }
                self.holdToItsTime("a choice", asked: asked, queued: queued)
                defer { self.music.beforeTheFirstChange = nil }
                self.setSequenceRunning(true)
                defer { self.setSequenceRunning(false) }
                self.nothingStandsAnyMore()
                self.beHeard()
                do {
                    let result = try self.service.play(
                        reference, album: album, country: self.parts.country, shuffle: shuffle,
                        endsRepeatOfOne: self.parts.playEndsRepeatOfOne,
                        isCancelled: { self.currentGeneration() != mine },
                        // Nobody else looks at Music while a sequence holds its queue.
                        playsOn: { self.poll() },
                        report: { stage in
                            if stage == .starting { self.station.goesToMusic(reference) }
                            // The last stage is sent below, with what went wrong.
                            switch stage {
                            case .playing, .failed: break
                            default: send(Messages.playEvent(request: request, stage: stage))
                            }
                        }
                    )
                    switch result.outcome.straight {
                    case .stayed?: self.log("Music did not go straight to the track chosen, and stayed where it was. The track was started without that.")
                    case .elsewhere?: self.log("Music was sent straight to the track chosen and went to another. The track was started without that.")
                    case .reached? where result.outcome.straightSent > 1: self.log("Music went straight to the track chosen when it was told a second time.")
                    case .reached?, nil: break
                    }
                    if result.outcome.begunAgainForShuffle {
                        self.log("A playlist was begun twice: Music's shuffle was \(shuffle == true ? "off" : "on"), and Music said so only once it had begun.")
                    }
                    if let error = result.error {
                        send(Messages.playEvent(request: request, stage: .failed(.musicDidNotStart), reason: error, leftOn: result.outcome.leftOn))
                    } else {
                        send(Messages.playEvent(request: request, stage: .playing))
                    }
                } catch let error as RemoteError {
                    failed(error)
                } catch {
                    failed(RemoteError(.playFailed, "\(error)"))
                }
                // The sequence has watched Music itself, so what it left is told as it is found.
                self.between.standsStill()
                self.remotesWentOnAt = Clocks.continuous()
                // And whoever chose what Music does not play has been told why. That is not gone past.
                self.afterAnError.aRemoteActs(at: self.parts.clock())
                self.lookNowAndAgain()
            }
        }
        if case let .catalog(albumID, _) = reference {
            tapped {
                let isMine = { self.currentGeneration() == mine }
                let found = isMine() ? self.album(albumID, for: "a choice", asked: asked, while: isMine) : nil
                guard let found, isMine() else {
                    failed(replaced)
                    return
                }
                switch found {
                case let .success(album): onMusic(album)
                case let .failure(error): failed(error)
                }
            }
        } else {
            onMusic(nil)
        }
    }

    /// Has Music go on by itself where it paused for an error of its own and still stands there. On the
    /// Music queue.
    private func goOnAfterAnError(_ pausedAt: Date) {
        // What a remote has asked for comes first, and may be about just this.
        guard !doesACommandWait(), afterAnError.isDue(pausedAt, at: parts.clock()) else { return }
        let mine = currentGeneration()
        let databaseID: Int?
        do {
            databaseID = try service.standsAtTheBeginning()
        } catch let error as RemoteError where error.code == .musicTimeout {
            // Asked again at the next tick, for as long as it is due.
            return
        } catch {
            afterAnError.isSeenTo(pausedAt)
            log("Music paused for an error of its own, and the helper leaves it so: \((error as? RemoteError)?.message ?? "\(error)")")
            return
        }
        afterAnError.isSeenTo(pausedAt)
        // Somebody at the Mac was quicker.
        guard let databaseID else { return }
        afterAnError.goesOn(at: parts.clock())
        goOn(past: databaseID, byItself: true, generation: mine)
    }

    /// Has Music go on past a track that it came to and does not play, for a remote that has its answer
    /// by now, or by itself. It holds the Music queue meanwhile, and the state says what came of it. On
    /// that queue.
    private func goOn(past databaseID: Int, byItself: Bool = false, generation mine: Int) {
        setSequenceRunning(true)
        defer { setSequenceRunning(false) }
        nothingStandsAnyMore()
        let why: String?
        do {
            why = try service.goOn(past: databaseID, isCancelled: { self.currentGeneration() != mine }).failure?.rawValue
        } catch {
            why = (error as? RemoteError)?.code.rawValue ?? "\(error)"
        }
        let who = byItself ? "It paused there for an error of its own, and the helper" : "A remote"
        log("Music did not play track-\(databaseID), which it came to by itself. \(who) had it go on: \(why ?? "it plays the next one").")
        if why == nil {
            // Whoever tapped play knows.
            if byItself { standstill.wentOn(at: Clocks.continuous()) }
        } else if let now = try? music.nowPlaying() {
            // A second tap ends the first one's work. Where Music had got to the next track by then it is
            // about to play it, and that tap is not to go past this one as well.
            let isAnotherTrack = now.track.map { $0.databaseID != databaseID } ?? false
            if !isAnotherTrack || currentGeneration() == mine { standstill.didNotGoOn(now, at: Clocks.continuous()) }
        }
        between.standsStill()
        lookNowAndAgain()
    }

    /// Something is done about a Music that stands still, and the remotes are told so at once. The look
    /// that would tell them waits until that is through. On the Music queue.
    private func nothingStandsAnyMore() {
        standstill.forget()
        serverQueue.async {
            guard var state = self.lastStateAsOfNow(), state.standstill != nil else { return }
            state.standstill = nil
            self.lastState = state
            self.server.broadcast(Messages.event("state", state.json))
        }
    }

    @discardableResult
    private func newGeneration() -> Int {
        generationLock.lock()
        defer { generationLock.unlock() }
        generation += 1
        return generation
    }

    /// Counts a search of the catalog a client sent.
    private func newSearch(of client: Int) -> AskedSearch {
        generationLock.lock()
        defer { generationLock.unlock() }
        searchesCounted += 1
        lastSearches[client] = searchesCounted
        return AskedSearch(client: client, number: searchesCounted, at: Self.uptime)
    }

    /// Whether the client has sent no other search of the catalog since.
    private func isNewest(_ search: AskedSearch) -> Bool {
        generationLock.lock()
        defer { generationLock.unlock() }
        return lastSearches[search.client] == search.number
    }

    /// Has what somebody tapped its turn on the search queue: an album or an artist to open, or a
    /// track of the catalog to play or to put next. Nobody who taps waits for the originals of a
    /// search, their own or another's: what is still being asked for them is given up then.
    private func tapped(_ work: @escaping @Sendable () -> Void) {
        generationLock.lock()
        tapsWaiting += 1
        generationLock.unlock()
        searchQueue.async {
            self.generationLock.lock()
            self.tapsWaiting -= 1
            self.generationLock.unlock()
            work()
        }
    }

    private var somebodyTapped: Bool {
        generationLock.lock()
        defer { generationLock.unlock() }
        return tapsWaiting > 0
    }

    private func currentGeneration() -> Int {
        generationLock.lock()
        defer { generationLock.unlock() }
        return generation
    }

    private func setSequenceRunning(_ running: Bool) {
        generationLock.lock()
        sequenceRunning = running
        generationLock.unlock()
    }

    private func isSequenceRunning() -> Bool {
        generationLock.lock()
        defer { generationLock.unlock() }
        return sequenceRunning
    }

    private func setPuttingNext(_ putting: Bool) {
        generationLock.lock()
        puttingNext = putting
        generationLock.unlock()
    }

    /// Counts a command or a choice of a remote that is put in the Music queue. From any queue.
    private func commandWaits() {
        generationLock.lock()
        commandsWaiting += 1
        generationLock.unlock()
    }

    private func commandHasItsTurn() {
        generationLock.lock()
        commandsWaiting -= 1
        generationLock.unlock()
    }

    private func doesACommandWait() -> Bool {
        generationLock.lock()
        defer { generationLock.unlock() }
        return commandsWaiting > 0
    }

    /// Notes that a client has said hello or that a command of a remote was sent. From any queue.
    private func listenerActed() {
        generationLock.lock()
        listenerActedAt = Clocks.continuous()
        generationLock.unlock()
    }

    private func lastActOfTheListener() -> Double {
        generationLock.lock()
        defer { generationLock.unlock() }
        return listenerActedAt
    }

    /// True while the Music queue is held for seconds on end: by a play sequence, or by a track
    /// being put next. A look at Music then waits, and what was last read answers meanwhile.
    private func isMusicQueueHeld() -> Bool {
        generationLock.lock()
        defer { generationLock.unlock() }
        return sequenceRunning || puttingNext
    }

    // MARK: Music, on the Music queue

    /// Runs `work` on the Music queue, answers with what it returns or with its error, and looks at
    /// Music again, since the request may have changed what is playing. `command` names a request
    /// that changes what Music does, for the log. Such a request is not sent late: `asked` is when it
    /// reached the helper, which is now unless something was looked up for it first.
    private func onMusic(
        _ id: Int, _ reply: @escaping (String) -> Void, command: String? = nil, asked: Double = Clocks.continuous(),
        _ work: @escaping () throws -> [String: Any]
    ) {
        onMusicOrLater(id, reply, command: command, asked: asked) { try work() }
    }

    /// The same, for work that may keep the request and answer it later. It then returns nil, and
    /// the client is told nothing here.
    private func onMusicOrLater(
        _ id: Int, _ reply: @escaping (String) -> Void, command: String? = nil, asked: Double = Clocks.continuous(),
        _ work: @escaping () throws -> [String: Any]?
    ) {
        let queued = Clocks.continuous()
        // A Music that is not answering is known here already, and the client is told at once. Its
        // turn in the queue would come only when the question now waiting on Music has run out.
        if let refusal = refusal(of: command, asked: asked, queued: queued) {
            reply(Messages.failure(id: id, refusal))
            queueLook()
            return
        }
        if command != nil { commandWaits() }
        musicQueue.async {
            if command != nil { self.commandHasItsTurn() }
            defer { if command != nil { self.listenerActed() } }
            // Asked again when its turn has come: what was before it may have found Music silent,
            // or have kept it waiting too long.
            if let refusal = self.refusal(of: command, asked: asked, queued: queued) {
                reply(Messages.failure(id: id, refusal))
                // The look that finds Music answering again is what lets the next request through.
                self.queueLook()
                return
            }
            if let command { self.holdToItsTime(command, asked: asked, queued: queued) }
            defer { if command != nil { self.music.beforeTheFirstChange = nil } }
            do {
                guard let answer = try work() else { return }
                reply(Messages.reply(id: id, answer))
            } catch let error as RemoteError {
                reply(Messages.failure(id: id, error))
            } catch let error as MusicError {
                reply(Messages.failure(id: id, RemoteError(error)))
            } catch {
                reply(Messages.failure(id: id, RemoteError(.playFailed, "\(error)")))
            }
            self.lookNowAndAgain()
        }
    }

    /// Adds a track to a playlist by `add`, and writes to the log how that went: the track by its
    /// number, how long it took, and whether Music put it in the library first. The Mac's other
    /// commands wait meanwhile, and the log shows how long. It names no title and no playlist.
    private func logged(addingTrack databaseID: Int, _ add: () throws -> Bool) throws -> Bool {
        let began = Clocks.continuous()
        func took() -> String { String(format: "%.1f s", Clocks.continuous() - began) }
        do {
            let tookItIn = try add()
            log("track-\(databaseID) was \(tookItIn ? "put in the library and " : "")added to a playlist, in \(took()).")
            return tookItIn
        } catch let error as RemoteError {
            // The words of `notAdded` are the helper's own. Another refusal may have Music's, which
            // can name what they are about, so it is written by its code.
            let why = error.code == .notAdded ? error.message : "\(error.code.rawValue)."
            log("track-\(databaseID) was not added to a playlist, after \(took()): \(why)")
            throw error
        }
    }

    // MARK: The library, kept

    private func kept<Value>(_ read: (HelperRuntime) -> Value) -> Value {
        keptLock.lock()
        defer { keptLock.unlock() }
        return read(self)
    }

    private func keep(_ write: (HelperRuntime) -> Void) {
        keptLock.lock()
        defer { keptLock.unlock() }
        write(self)
    }

    /// Answers with what was read of Music a short while ago when that will do, and otherwise asks
    /// Music in its turn and keeps what it gives. On the server's queue.
    ///
    /// What is kept answers at once, without Music: a handset that pages through a list, or goes
    /// from the artists to one artist's albums, is answered from memory. It also answers, however
    /// old, when Music cannot be asked now: while Music is not answering, and while a play sequence
    /// holds the Music queue. The lists are then as they last were, which is more use to whoever
    /// is looking through them than no list.
    private func fromKept<Value>(
        _ id: Int, _ reply: @escaping (String) -> Void, fresh: Bool,
        kept: @escaping () -> (value: Value, at: Double)?, read: @escaping () throws -> Value,
        keep: @escaping (Value, Double) -> Void, answer: @escaping (Value) -> [String: Any]
    ) {
        let goodFor = fresh ? parts.libraryFreshAfter : parts.libraryKeptFor
        if let have = kept(), Clocks.continuous() - have.at <= goodFor || music.leftUnanswered || isMusicQueueHeld() {
            reply(Messages.reply(id: id, answer(have.value)))
            return
        }
        onMusic(id, reply) {
            // Another request may have had it read while this one waited its turn.
            if let have = kept(), Clocks.continuous() - have.at <= goodFor { return answer(have.value) }
            let value = try read()
            keep(value, Clocks.continuous())
            return answer(value)
        }
    }

    /// Why a request is not put to Music, or nil when it is to be. `command` is nil for a request
    /// that only reads, which may be answered late. `asked` is when the request reached the helper, and
    /// `queued` when it was put in the Music queue. From the server's queue when the request comes, and
    /// from the Music queue when its turn has come.
    private func refusal(of command: String?, asked: Double, queued: Double) -> RemoteError? {
        if music.leftUnanswered {
            if let command { log("Music is not answering. Not sent: \(command).") }
            return RemoteError(.musicTimeout, "Music is not answering. Nothing was sent to it.")
        }
        let now = Clocks.continuous()
        if let command, now - asked > parts.commandWithin {
            log("Music was busy for \(Self.seconds(((now - queued) * 10).rounded() / 10)) seconds. Not sent: \(command).")
            return RemoteError(.musicTimeout, "Music was busy, and the command waited too long to be sent.")
        }
        return nil
    }

    /// Has a command that is about to begin asked once more whether it is in time, before the first thing it
    /// changes in Music. It begins with questions, and Music can take long over those. On the Music queue.
    private func holdToItsTime(_ command: String, asked: Double, queued: Double) {
        music.beforeTheFirstChange = { [unowned self] in
            if let refusal = refusal(of: command, asked: asked, queued: queued) { throw refusal }
        }
    }

    private static func words(for action: TransportAction) -> String {
        switch action {
        case .play: "play"
        case .pause: "pause"
        case .playpause: "play or pause"
        case .next: "next track"
        case .back: "back"
        case .previous: "previous track"
        case .seek: "a new position"
        }
    }

    /// Writes a line to the helper's log, from any queue.
    private func log(_ line: String) {
        serverQueue.async { self.server.log(line) }
    }

    /// Music goes on reporting its old state for a moment after a command. So it is looked at now,
    /// and again shortly, without waiting for the next tick.
    private func lookNowAndAgain() {
        queueLook()
        // Most often Music has caught up in under half a second. Now and then it takes longer.
        musicQueue.asyncAfter(deadline: .now() + 0.4) { self.queueLook() }
        musicQueue.asyncAfter(deadline: .now() + 1.0) { self.queueLook() }
    }

    /// Music is asked once a second while it plays and for a moment after, and once every five
    /// seconds while it does not.
    /// After a look that failed it is asked again at the next tick: a Music that left the question
    /// unanswered, so that requests are let through as soon as it answers, and one that answered
    /// with an error, so that the remotes have their track back. And one that is being opened for a
    /// remote is looked for at every tick.
    ///
    /// With no client connected Music is left alone, but for one that paused for an error of its own.
    /// RateCue's status says so, a small file that is read at every tick.
    private func tick() {
        ticksSincePoll += 1
        let due = lastPlayer == .playing || Clocks.continuous() - lastPlayedAt <= parts.looksOnFor || music.leftUnanswered || ticksSincePoll >= 5
        let pausedAt = parts.rateCue()?.pausedForErrorAt.flatMap { afterAnError.isDue($0, at: parts.clock()) ? $0 : nil }
        serverQueue.async {
            // A helper that knows no remote leaves Music alone. macOS might ask whether it may control
            // Music, at a moment when nobody has asked for anything.
            if let pausedAt, self.server.knowsARemote { self.musicQueue.async { self.goOnAfterAnError(pausedAt) } }
            guard self.clients > 0, due || self.opening != nil else { return }
            self.queueLook()
        }
    }

    /// Puts a look at Music in the Music queue, unless one waits there already. From any queue.
    ///
    /// The look that waits has not begun, so it will see whatever this one was asked for. Until
    /// Dec 22, 2026 every request was followed by a look of its own before the next request had
    /// its turn, and by two more shortly after. Behind a Music that kept each look waiting ten
    /// seconds, every tap on a remote waited for the looks of the taps before it.
    private func queueLook() {
        generationLock.lock()
        let waiting = lookWaiting
        lookWaiting = true
        generationLock.unlock()
        guard !waiting else { return }
        musicQueue.async {
            self.generationLock.lock()
            self.lookWaiting = false
            self.generationLock.unlock()
            self.poll()
        }
    }

    private func poll() {
        let look = look()
        serverQueue.async { self.took(look) }
    }

    /// What a look at Music found, and when it was begun.
    private struct Look {
        let state: RemoteState
        let asked: Double
        /// True when it seems to have fallen between two tracks, as `BetweenTracks` has it.
        let isBetweenTracks: Bool
    }

    /// Looks at Music, and again soon when the look fell between two tracks. On the Music queue.
    private func look() -> Look {
        let asked = Clocks.continuous()
        let (state, isBetweenTracks) = readState()
        if isBetweenTracks { musicQueue.asyncAfter(deadline: .now() + Self.looksAgainAfter) { self.queueLook() } }
        return Look(state: state, asked: asked, isBetweenTracks: isBetweenTracks)
    }

    /// A look at Music has come back. On the server's queue.
    private func took(_ look: Look) {
        let state = look.state
        noteWhetherMusicAnswers(state, asked: look.asked)
        noteTheOpening(state)
        // Whoever has said hello and waits is answered with it. The others are told when it differs
        // from what they were last told, as a client told that Music was not answering then is.
        let waiting = greetings
        greetings = []
        if look.isBetweenTracks {
            // The others are told nothing of it, and whoever waits is told what they were last told.
            let last = lastStateAsOfNow() ?? state
            waiting.forEach { $0.answer(last.json) }
            return
        }
        lastStateAt = Clocks.continuous()
        waiting.forEach { $0.answer(state.json) }
        tell(state, greeted: waiting.count)
    }

    /// Writes to the helper's log when Music stops answering and when it answers again. Without
    /// these two lines the log said nothing of a minute in which the helper could do nothing.
    private func noteWhetherMusicAnswers(_ state: RemoteState, asked: Double) {
        let unanswered = state.notices.contains("musicNotAnswering")
        if unanswered, unansweredSince == nil {
            unansweredSince = asked
            server.log("Music did not answer when asked what is playing.")
        } else if !unanswered, let since = unansweredSince {
            unansweredSince = nil
            server.log("Music answers again, \(Int((Clocks.continuous() - since).rounded())) seconds after the first question it left unanswered.")
        }
    }

    /// Asks Music what is playing and reads RateCue's status. The second value is true when it seems
    /// that Music was asked between two tracks. On the Music queue.
    private func readState() -> (RemoteState, isBetweenTracks: Bool) {
        ticksSincePoll = 0
        let music: Result<NowPlaying, MusicError>
        var isBetweenTracks = false
        var isAStation = false
        var levelIsUnsettled = false
        // The position is the last thing that Music is asked, so this is when it was read. What comes after takes time of its own.
        var readAt: Date?
        do {
            let now = try self.music.nowPlaying()
            readAt = parts.clock()
            noteWhatPlays(now)
            let seen = Clocks.continuous()
            isBetweenTracks = between.take(now, at: seen)
            standstill.take(now, at: seen)
            afterASleep.take(now, at: seen, wake: parts.lastWake())
            station.take(now, at: seen)
            isAStation = station.plays(now)
            levelIsUnsettled = station.levelIsUnsettled(at: seen)
            if now.state == .playing { lastPlayedAt = seen }
            music = .success(now)
        } catch let error as MusicError {
            music = .failure(error)
        } catch {
            music = .failure(.unreadableReply)
        }
        switch music {
        case let .success(now): lastPlayer = now.state
        case .failure(.notRunning), .failure(.notAllowed):
            lastPlayer = .stopped
            lastPlayedAt = -.infinity
            between.standsStill()
            standstill.forget()
            station.forget()
        // A look that failed says nothing of what Music does, and the state has no track until one
        // succeeds. Until Dec 26, 2026 a Music that answered with an error was taken for one that
        // had stopped, and the next look came at the fifth tick.
        case .failure: lastPlayer = .playing
        }
        // Music passes through "paused" with nothing loaded for a moment as it quits. Only a Music
        // that stays there is said to be not responding.
        var confirmed = false
        if case let .success(now) = music, MusicFitness.looksStuck(now) {
            let since = stuckSince ?? Clocks.continuous()
            stuckSince = since
            confirmed = Clocks.continuous() - since >= Self.stuckAfter
            // Looked at again soon, so that the notice comes when it is due and not five seconds late.
            if !confirmed { lastPlayer = .playing }
        } else {
            stuckSince = nil
        }
        let state = StateBuilder.make(
            music: music, rateCue: parts.rateCue(), now: parts.clock(), readAt: readAt, stuckIsConfirmed: confirmed, showsAnAlert: parts.music.showsAnAlert,
            opensMusic: parts.openMusic != nil, standstill: standstill.told(at: Clocks.continuous()), station: isAStation,
            levelIsUnsettled: levelIsUnsettled
        )
        return (state, isBetweenTracks)
    }

    // MARK: The catalog, on the search queue

    private func searchCatalog(_ asked: AskedSearch, id: Int, text: String, kind: SearchKind, limit: Int) -> String {
        let key = "\(kind.rawValue)|\(limit)|\(text.lowercased())"
        let now = ProcessInfo.processInfo.systemUptime
        func answer<Line>(_ found: Found<Line>, _ item: (Line) -> ResultItem) -> String {
            var fields: [String: Any] = ["results": lines(found.lines.map(item))]
            if found.hasOriginals { fields["originals"] = true } else if let wait = found.againAfter { fields["retryAfter"] = wait }
            return Messages.reply(id: id, fields)
        }
        do {
            switch kind {
            case .songs:
                let found = try found(kept: \.songAnswers, under: key, at: now, asked) {
                    try self.parts.catalog.songs(matching: text, limit: limit)
                } withOriginals: {
                    try self.songsWithOriginals($0, for: text, limit: limit, while: $1)
                }
                rememberCovers(ofTracks: found.lines)
                return answer(found, ResultItem.init(track:))
            case .albums:
                let found = try found(kept: \.albumAnswers, under: key, at: now, asked) {
                    try self.parts.catalog.albums(matching: text, limit: limit)
                } withOriginals: {
                    try self.albumsWithOriginals($0, for: text, limit: limit, while: $1)
                }
                rememberCovers(ofAlbums: found.lines)
                return answer(found, ResultItem.init(album:))
            case .artists:
                if let kept = artistAnswers.value(for: key, at: now) {
                    return Messages.reply(id: id, ["results": kept.map { ResultItem(artist: $0).json }])
                }
                try admit(now)
                let found = try parts.catalog.artists(matching: text, limit: limit)
                artistAnswers.keep(found, for: key, at: now)
                return Messages.reply(id: id, ["results": found.map { ResultItem(artist: $0).json }])
            }
        } catch let error as RemoteError {
            return Messages.failure(id: id, error)
        } catch {
            return Messages.failure(id: id, RemoteError(.searchUnavailable, "Apple's search service did not answer."))
        }
    }

    // MARK: The originals, which Apple's search leaves out

    /// An answer with the originals that were found, and why not all were looked for that might be.
    private typealias Looked<Line> = (lines: [Line], missed: (any Error)?)

    /// What a search found, from what was kept or from the service, with the originals put in. The
    /// search has its answer without them when their lists do not come in time, when too many
    /// searches were made a moment ago, when somebody has tapped something, and when the client has
    /// typed on: a newer search waits then, and what was being asked for this one is given up. They
    /// are looked for the next time the same is searched for.
    private func found<Line>(
        kept: ReferenceWritableKeyPath<HelperRuntime, RecentAnswers<Found<Line>>>, under key: String, at now: Double, _ asked: AskedSearch,
        search: () throws -> [Line], withOriginals: ([Line], @escaping () -> Bool) throws -> Looked<Line>
    ) throws -> Found<Line> {
        var found: Found<Line>
        if let before = self[keyPath: kept].value(for: key, at: now) {
            if before.hasOriginals { return before }
            found = before
        } else {
            try admit(now)
            found = Found(lines: try search())
        }
        let until = min(Self.uptime + parts.originalsWithin, asked.at + parts.originalsUntil)
        found.againAfter = nil
        do {
            let looked = try withOriginals(found.lines) { self.isNewest(asked) && !self.somebodyTapped && Self.uptime < until }
            found.lines = looked.lines
            if let missed = looked.missed { throw missed }
            found.hasOriginals = true
            lastNoOriginals = ""
        } catch {
            // Whoever typed on does not look at this answer.
            if isNewest(asked) { found.againAfter = noOriginals(because: error) }
        }
        self[keyPath: kept].keep(found, for: key, at: now)
        return found
    }

    /// Writes to the log why a search was answered without the originals, once for each reason in a
    /// row, and gives the seconds after which it may be sent again for them. The log holds no text
    /// that was searched for, and no word of a search that somebody's tap ended.
    private func noOriginals(because error: any Error) -> Int {
        if somebodyTapped { return Self.originalsAgainAfter }
        let limited = (error as? RemoteError)?.code == .searchLimited
        let why = limited ? "too many searches were made a moment ago" : "Apple's search service did not give an artist's list in time"
        if why != lastNoOriginals { log("A search was answered without the originals that Apple's search leaves out: \(why).") }
        lastNoOriginals = why
        // Two questions are what it mostly takes: who the artist is, and the artist's list.
        let wait = limited ? limiter.wait(for: 2, at: Self.uptime, leaving: Self.searchesLeftToWhoeverTypes) : nil
        return wait ?? Self.originalsAgainAfter
    }

    /// Lets a question for the originals out, or says why not.
    private func admitForOriginals(while wanted: () -> Bool) throws {
        guard wanted() else { throw SearchService.Failure.givenUp }
        try admit(Self.uptime, leaving: Self.searchesLeftToWhoeverTypes)
    }

    /// The songs of an answer with the originals among them. One question goes out for the lists of
    /// all the artists it takes, and none for lists that were had within the hour. Where a clean
    /// edition near the top has no original in them, its artist's albums are asked for and then that
    /// album's songs.
    private func songsWithOriginals(_ found: [CatalogTrack], for text: String, limit: Int, while wanted: () -> Bool) throws -> Looked<CatalogTrack> {
        let (named, credited) = try self.wanted(for: text, found, while: wanted)
        let artists = Originals.artists(whoseListsHave: found, named: named)
        let each = artists.count < 3 ? Self.songsOfEach : Self.songsOfEachOfThree
        var lists: [Int: [CatalogTrack]] = [:]
        for artist in artists {
            if let kept = artistsSongs.value(for: String(artist), at: Self.uptime), kept.whole || kept.songs.count >= each { lists[artist] = kept.songs }
        }
        func ask(for artists: [Int], _ most: Int) throws {
            try admitForOriginals(while: wanted)
            let given = try parts.catalog.songs(ofArtists: artists, limit: most, while: wanted)
            for artist in artists {
                let songs = given[artist] ?? []
                artistsSongs.keep(ArtistsSongs(songs: songs, whole: songs.count < most || most == Self.mostSongsOfAnArtist), for: String(artist), at: Self.uptime)
                lists[artist] = songs
            }
        }
        let missing = artists.filter { lists[$0] == nil }
        if !missing.isEmpty { try ask(for: missing, each) }
        // What follows is for a song far down in its artist's list, and the answer has what was found
        // by then where it fails.
        var more: [CatalogTrack] = [], missed: (any Error)?
        do {
            if let artist = named.first?.artistID, Originals.wantsMore(for: text, than: found, and: lists),
               artistsSongs.value(for: String(artist), at: Self.uptime)?.whole == false {
                try ask(for: [artist], Self.mostSongsOfAnArtist)
            }
            let lacking = Originals.lackingTheirs(in: found, from: lists, for: text)
            if !lacking.isEmpty {
                let albums = try albumLists(of: Originals.artists(whoseListsHave: lacking, named: []), while: wanted)
                let numbers = Originals.albums(ofTheOriginalsOf: lacking, among: albums.values.flatMap { $0 })
                if !numbers.isEmpty {
                    try admitForOriginals(while: wanted)
                    more = try parts.catalog.songs(ofAlbums: numbers, while: wanted)
                }
            }
        } catch {
            missed = error
        }
        return (Originals.placed(in: found, from: lists, and: more, for: text, credited: credited, limit: limit), missed)
    }

    private func albumsWithOriginals(
        _ found: [CatalogAlbumSummary], for text: String, limit: Int, while wanted: () -> Bool
    ) throws -> Looked<CatalogAlbumSummary> {
        let (named, credited) = try self.wanted(for: text, found, while: wanted)
        let lists = try albumLists(of: Originals.artists(whoseListsHave: found, named: named), while: wanted)
        return (Originals.placed(in: found, from: lists, for: text, credited: credited, limit: limit), nil)
    }

    /// The artists an answer's originals are looked for by: whom the text names, and else the one whom
    /// covers in the answer credit, whose number is given as well then.
    ///
    /// Whoever is named is mostly in the answer. Where nobody there is, it may be somebody whose every
    /// song with these words is explicit: one who was named before, or one whom the service finds by
    /// the whole text.
    private func wanted<Line: CatalogLine>(
        for text: String, _ found: [Line], while wanted: () -> Bool
    ) throws -> (artists: [CatalogArtistSummary], credited: Int?) {
        let here = Originals.artists(of: found), before = artistsNamed.sorted { $0.key < $1.key }.map { CatalogArtistSummary(artistID: $0.key, name: $0.value) }
        for some in [here, before] {
            let named = Originals.named(in: text, of: some)
            if Originals.areMeant(named, by: text, in: found) { return (remember(named), nil) }
        }
        let credited = Originals.credited(in: found)
        // The service is asked by the text, unless that is a song's title or names the one who is credited.
        if Originals.mayNameAnother(text, than: found), credited.map({ !Originals.names(text, $0) }) ?? true {
            let named = Originals.named(in: text, of: try artists(by: text, while: wanted))
            if !named.isEmpty { return (remember(named), nil) }
        }
        guard let credited else { return ([], nil) }
        var artist = (here + before).first { Originals.isNamed($0.name, credited) }
        if artist == nil {
            artist = try artists(by: credited, while: wanted).first { Originals.isNamed($0.name, credited) }
        }
        return (remember(artist.map { [$0] } ?? []), artist?.artistID)
    }

    /// The artists the service finds by a whole text, kept or asked for. It is the question of a
    /// search for artists, and is kept as one: a search that is sent again for its originals does not
    /// ask it twice.
    private func artists(by text: String, while wanted: () -> Bool) throws -> [CatalogArtistSummary] {
        let key = "\(SearchKind.artists.rawValue)|10|\(text.lowercased())"
        if let kept = artistAnswers.value(for: key, at: Self.uptime) { return kept }
        try admitForOriginals(while: wanted)
        let found = try parts.catalog.artists(matching: text, limit: 10, while: wanted)
        artistAnswers.keep(found, for: key, at: Self.uptime)
        return found
    }

    private func remember(_ artists: [CatalogArtistSummary]) -> [CatalogArtistSummary] {
        if artistsNamed.count > Self.mostArtistsNamed { artistsNamed = [:] }
        for artist in artists { artistsNamed[artist.artistID] = artist.name }
        return artists
    }

    /// The lists of these artists' albums, kept or asked for in one question.
    private func albumLists(of artists: [Int], while wanted: () -> Bool) throws -> [Int: [CatalogAlbumSummary]] {
        var lists: [Int: [CatalogAlbumSummary]] = [:]
        for artist in artists { lists[artist] = artistsAlbumLists.value(for: String(artist), at: Self.uptime) }
        let missing = artists.filter { lists[$0] == nil }
        guard !missing.isEmpty else { return lists }
        try admitForOriginals(while: wanted)
        let given = try parts.catalog.albums(ofArtists: missing, while: wanted)
        for artist in missing {
            artistsAlbumLists.keep(given[artist] ?? [], for: String(artist), at: Self.uptime)
            lists[artist] = given[artist] ?? []
        }
        return lists
    }

    private static var uptime: Double { ProcessInfo.processInfo.systemUptime }

    /// The album of a track that somebody tapped to play or to put next, for `command`, which reached the
    /// helper at `asked`. The time Apple's search service takes is part of the time such a tap has
    /// (`commandWithin`): it can take 15 seconds, and by then the remote has stopped waiting. So the lookup
    /// is given up when that time is over, and Music is sent nothing. It is also given up as soon as
    /// `wanted` says no, and whoever tapped something else meanwhile does not wait for it. On the search
    /// queue.
    private func album(
        _ albumID: Int, for command: String, asked: Double, while wanted: () -> Bool = { true }
    ) -> Result<CatalogAlbum, RemoteError> {
        let isInTime = { Clocks.continuous() - asked <= self.parts.commandWithin }
        // Its turn can come too late as well, after another lookup. Apple is then asked nothing.
        if isInTime() {
            let found = album(albumID) { isInTime() && wanted() }
            if isInTime() { return found }
        }
        log("Apple's search service took longer than \(Self.seconds(parts.commandWithin)) seconds. Not sent: \(command).")
        return .failure(RemoteError(.searchUnavailable, "Apple's search service did not answer in time. Nothing was sent to Music."))
    }

    private func album(_ albumID: Int, while wanted: () -> Bool = { true }) -> Result<CatalogAlbum, RemoteError> {
        let now = ProcessInfo.processInfo.systemUptime
        if let kept = albums.value(for: String(albumID), at: now) {
            rememberCovers(of: kept)
            return .success(kept)
        }
        do {
            try admit(now)
            let album = try parts.catalog.album(albumID, while: wanted)
            albums.keep(album, for: String(albumID), at: now)
            rememberCovers(of: album)
            return .success(album)
        } catch let error as RemoteError {
            return .failure(error)
        } catch {
            return .failure(RemoteError(.searchUnavailable, "Apple's search service did not answer."))
        }
    }

    private func albums(ofArtist artistID: Int, leaving spare: Int = 0) -> Result<CatalogArtistAlbums, RemoteError> {
        let now = ProcessInfo.processInfo.systemUptime
        if let kept = artistsAlbums.value(for: String(artistID), at: now) {
            rememberCovers(ofAlbums: kept.albums)
            return .success(kept)
        }
        do {
            try admit(now, leaving: spare)
            let artist = try parts.catalog.albums(ofArtist: artistID)
            artistsAlbums.keep(artist, for: String(artistID), at: now)
            rememberCovers(ofAlbums: artist.albums)
            return .success(artist)
        } catch let error as RemoteError {
            return .failure(error)
        } catch CatalogParser.Failure.noArtist {
            return .failure(RemoteError(.badRequest, "Apple Music has no such artist."))
        } catch {
            return .failure(RemoteError(.searchUnavailable, "Apple's search service did not answer."))
        }
    }

    // MARK: Covers from Apple's image host

    /// The lines of an answer as they are sent. A helper with no way to Apple's image host names no
    /// cover, since it could give none.
    private func lines(_ items: [ResultItem]) -> [[String: Any]] {
        guard parts.covers == nil else { return items.map(\.json) }
        return items.map { item in
            var plain = item
            plain.artwork = nil
            return plain.json
        }
    }

    private func rememberCovers(ofTracks tracks: [CatalogTrack]) {
        coverLock.lock()
        for track in tracks { knownCovers.remember(albumID: track.albumID, address: track.artworkURL) }
        coverLock.unlock()
    }

    private func rememberCovers(ofAlbums albums: [CatalogAlbumSummary]) {
        coverLock.lock()
        for album in albums { knownCovers.remember(albumID: album.albumID, address: album.artworkURL) }
        coverLock.unlock()
    }

    /// Answers a request for the cover of a line of a list, by the name the line was given. Music is
    /// not asked for a picture. Where an answer of the search service gave the cover's address, it is
    /// fetched, and waits behind no search. Where none has, the address is looked for first, which
    /// counts among the searches of a minute. When those are used up the answer says so, and when to
    /// ask again.
    ///
    /// `known` gives the address where the helper has one, and `find` looks for it.
    private func lineCover(
        size: Int, id: Int, _ reply: @escaping (String) -> Void, known: @escaping (KnownCovers) -> String?, find: @escaping () throws -> String?
    ) {
        let none: (String, RemoteError) -> Void = { why, error in
            let isNew = self.underCoverLock {
                defer { self.lastCoverNotGiven = why }
                return why != self.lastCoverNotGiven
            }
            // Once for each reason in a row: a list asks for many covers, and none is named here.
            if isNew { self.log("No cover was given for a line of a list: \(why).") }
            reply(Messages.failure(id: id, error))
        }
        let noPicture = RemoteError(.badRequest, "There is no picture for that.")
        guard parts.covers != nil else { return none("this helper has no way to Apple's image host", noPicture) }
        let fetch: (String) -> Void = { address in
            self.coverFetches.run {
                do {
                    let jpeg = try self.cover(at: address, side: size)
                    reply(Messages.reply(id: id, ["mime": "image/jpeg", "data": jpeg.base64EncodedString()]))
                } catch {
                    none("Apple's image host gave none: \(Self.words(for: error))", noPicture)
                }
            }
        }
        let address = { self.underCoverLock { known(self.knownCovers) } }
        if let address = address() { return fetch(address) }
        coverSearches.run {
            do {
                // One that waited behind another for the same album finds its answer here.
                if let found = try address() ?? find() { fetch(found) } else { none("the search service named no cover for the album", noPicture) }
            } catch let error as RemoteError where error.code == .searchLimited {
                none("too many searches were made a moment ago", error)
            } catch {
                none("Apple's search service did not answer", noPicture)
            }
        }
    }

    private func underCoverLock<Value>(_ body: () throws -> Value) rethrows -> Value {
        coverLock.lock()
        defer { coverLock.unlock() }
        return try body()
    }

    /// Has the next question for an album ask for this one too. Under the cover lock.
    private func want(album albumID: Int) {
        guard knownCovers.address(albumID: albumID) == nil, !albumsWanted.contains(albumID), !albumsNotFound.contains(albumID) else { return }
        albumsWanted.append(albumID)
        if albumsWanted.count > KnownCovers.most { albumsWanted.removeFirst() }
    }

    /// The address of an album's cover, asked of the search service by the album's number. One
    /// question has the other albums that are wanted as well, so that a playlist whose every track is
    /// of another album takes one and not fifty. Nil for an album the service does not have. On the
    /// search queue.
    private func askForCover(ofAlbum albumID: Int) throws -> String? {
        let together: [Int] = underCoverLock {
            guard !albumsNotFound.contains(albumID) else { return [] }
            return [albumID] + albumsWanted.reversed().filter { $0 != albumID }.prefix(Self.albumsAtOnce - 1)
        }
        guard !together.isEmpty else { return nil }
        try admit(ProcessInfo.processInfo.systemUptime, leaving: Self.searchesLeftToWhoeverTypes)
        let albums = try parts.catalog.albums(numbered: together)
        rememberCovers(ofAlbums: albums)
        return underCoverLock {
            albumsWanted.removeAll { together.contains($0) }
            albumsNotFound.append(contentsOf: together.filter { knownCovers.address(albumID: $0) == nil })
            if albumsNotFound.count > Self.notFoundKept { albumsNotFound.removeFirst(albumsNotFound.count - Self.notFoundKept) }
            return knownCovers.address(albumID: albumID)
        }
    }

    /// The address of the cover for a line of Up Next with a name made of words. Its album is asked for
    /// by the artist and the album. Where the service gives no such album, it is looked for among the
    /// albums of that name by anybody, and then in the artist's list of albums. The line's title is not
    /// sent. Nil where no way has it. A way that gave nothing is remembered, so that a cover that was
    /// put off half way is looked for from there on. Not from the search queue: each way has its own
    /// turn there.
    private func coverAddress(ofLineNamed name: String) throws -> String? {
        guard let line = lineNamed(name) else { return nil }
        let ways: [(TrackInfo) throws -> LinesAlbum?] = [
            { self.album(of: $0, among: try self.albumsByItsWords($0)) }, albumByAnybody, { self.album(of: $0, among: try self.albumsOfItsArtist($0)) }
        ]
        for look in ways.dropFirst(line.waysWithNothing) {
            let found = try searchQueue.sync { try look(line.track) }
            let address: String? = underCoverLock {
                guard let found, knownCovers.remember(named: name, address: found.address, isTheOnlyOne: found.isTheOnlyOne) else {
                    linesNamed[name]?.waysWithNothing += 1
                    return nil
                }
                knownCovers.remember(albumID: found.albumID, address: found.address)
                return found.address
            }
            if let address { return address }
        }
        return nil
    }

    /// The album a line of Up Next is on, the address of its cover, and whether the service gave no
    /// other album of that name by the same artist.
    private typealias LinesAlbum = (albumID: Int, address: String, isTheOnlyOne: Bool)

    private func album(of line: TrackInfo, among found: [CatalogAlbumSummary]) -> LinesAlbum? {
        guard let album = PlayingTrackSearch.album(of: line, among: found), let address = album.artworkURL else { return nil }
        return (album.albumID, address, !PlayingTrackSearch.hasNamesake(album, among: found))
    }

    /// Looks for the line's album by its name alone, for one that is not by the line's artist: a film's
    /// music is mostly by "Various Artists". An album of that name is the line's when it has the song,
    /// which the songs of those albums tell. Two questions, or one where there is no such album. On the
    /// search queue.
    private func albumByAnybody(_ line: TrackInfo) throws -> LinesAlbum? {
        try admit(ProcessInfo.processInfo.systemUptime, leaving: Self.searchesLeftToWhoeverTypes)
        let found = try parts.catalog.albums(matching: String(line.album.prefix(PlayingTrackSearch.longestText)), limit: 25)
        let named = PlayingTrackSearch.albumsByAnybody(named: line.album, among: found)
        guard !named.isEmpty else { return nil }
        try admit(ProcessInfo.processInfo.systemUptime, leaving: Self.searchesLeftToWhoeverTypes)
        let song = PlayingTrackSearch.song(line, on: try parts.catalog.songs(ofAlbums: named) { true })
        return song.flatMap { song in song.artworkURL.map { (song.albumID, $0, true) } }
    }

    /// The line that was given this name. A helper that was started again has given none yet, so Music
    /// is asked for its list, and the lines in it have their names from then on. Nil for a name that
    /// no line of it has. Not from the queue Music is asked for its list on.
    private func lineNamed(_ name: String) -> NamedLine? {
        let known = { self.underCoverLock { self.linesNamed[name] } }
        if let line = known() { return line }
        upNextQueue.sync {
            guard known() == nil, let list = try? parts.upNext?.upNext() else { return }
            _ = withCovers(list)
        }
        return known()
    }

    /// Every album the helper looks up, to list it, to play it or to put a track of it next, is
    /// remembered for the address of its cover.
    private func rememberCovers(of album: CatalogAlbum) {
        coverLock.lock()
        knownCovers.remember(album)
        coverLock.unlock()
    }

    /// The address of the cover Apple's search service named for the playing track, when it is a
    /// track of the catalog and the helper looked its album up, or its cover for a line of Up Next.
    /// From any queue.
    private func coverAddress(for track: TrackInfo) -> String? {
        guard track.fromCatalog, parts.covers != nil else { return nil }
        return underCoverLock {
            // What was found for a line of Up Next is known when its track comes to play.
            knownCovers.address(title: track.title, album: track.album)
                ?? CoverName.name(artist: track.artist, album: track.album).flatMap(knownCovers.addressOfTheOnlyOne(named:))
        }
    }

    /// True for a playing track whose cover Apple's search service is to be asked for by the
    /// track's words: a track of the catalog, with a title and an album, that was not looked for
    /// before without one being found. From any queue.
    private func isToBeLookedFor(_ track: TrackInfo) -> Bool {
        guard track.fromCatalog, parts.covers != nil, PlayingTrackSearch.text(for: track) != nil else { return false }
        coverLock.lock()
        defer { coverLock.unlock() }
        return !notFoundByTheirWords.contains(KnownCovers.key(title: track.title, album: track.album))
    }

    /// The address of the cover of a playing track of the catalog, asked of Apple's search service
    /// by the track's title, artist and album, and where none of the songs is the track, by the
    /// artist and the album. Where that gives no such album either, it is looked for in the list of
    /// the artist's albums. What is found is remembered, and so is a track for which nothing was
    /// found, which is then not asked for again. Nil when there is none, when the service did not
    /// answer, and when too many searches were made a moment ago: Music's own Remote service is then
    /// asked for the picture. Each question counts among the searches the helper is allowed in a
    /// minute, there are four at most, and none is asked where that would leave fewer than
    /// `searchesLeftToWhoeverTypes` for the rest of the minute. On the search queue.
    private func coverAddressByItsWords(for track: TrackInfo) -> String? {
        // A request that waited its turn behind another for the same track finds its answer here.
        if let known = coverAddress(for: track) { return known }
        guard isToBeLookedFor(track), let text = PlayingTrackSearch.text(for: track) else { return nil }
        let name = "track-\(track.databaseID)"
        do {
            try admit(ProcessInfo.processInfo.systemUptime, leaving: Self.searchesLeftToWhoeverTypes)
            let songs = try parts.catalog.songs(matching: text, limit: 25)
            // Each finding is written once for a track, since what was found is kept. These are the
            // pictures whose way the log has: a helper started again while a track waited is told
            // by them. The words are not written: the log holds no title and no search text.
            if let song = PlayingTrackSearch.match(track, among: songs), let address = song.artworkURL,
               keepCover(of: track, albumID: song.albumID, address: address) {
                log("The cover of \(name) was found by its words, at Apple's search service.")
                return address
            }
            var given = "\(songs.count) songs and none is the track"
            if PlayingTrackSearch.albumText(for: track) != nil {
                let albums = try albumsByItsWords(track)
                if let album = PlayingTrackSearch.album(of: track, among: albums), let address = album.artworkURL,
                   keepCover(of: track, albumID: album.albumID, address: address) {
                    log("The cover of \(name) was found by its album's words, at Apple's search service.")
                    return address
                }
                let itsArtists = try albumsOfItsArtist(track)
                if let album = PlayingTrackSearch.album(of: track, among: itsArtists), let address = album.artworkURL,
                   keepCover(of: track, albumID: album.albumID, address: address) {
                    log("The cover of \(name) was found among its artist's albums, at Apple's search service.")
                    return address
                }
                given = "\(songs.count) songs, \(albums.count) albums and \(itsArtists.count) albums of its artist, and none is the track or its album"
            }
            coverLock.lock()
            notFoundByTheirWords.append(KnownCovers.key(title: track.title, album: track.album))
            if notFoundByTheirWords.count > Self.notFoundKept { notFoundByTheirWords.removeFirst() }
            coverLock.unlock()
            log("No cover was found for \(name) by its words: Apple's search service gave \(given). Music's Remote service is asked for its picture.")
            return nil
        } catch {
            let why = (error as? RemoteError)?.code == .searchLimited ? "too many searches were made a moment ago" : "Apple's search service did not answer"
            // Once for each reason in a row: a handset asks for a picture again while it has none.
            if why != lastNotLookedFor {
                lastNotLookedFor = why
                log("The cover of \(name) was not looked for by its words: \(why). Music's Remote service is asked for its picture.")
            }
            return nil
        }
    }

    /// The albums Apple's search service gives for the artist and the album of a track of the catalog.
    /// None for a track without one of the two. On the search queue.
    private func albumsByItsWords(_ track: TrackInfo) throws -> [CatalogAlbumSummary] {
        guard let text = PlayingTrackSearch.albumText(for: track) else { return [] }
        try admit(ProcessInfo.processInfo.systemUptime, leaving: Self.searchesLeftToWhoeverTypes)
        return try parts.catalog.albums(matching: text, limit: 25)
    }

    /// The albums Apple's search service lists for the artist of a playing track, 200 at most. None
    /// when it has no artist of that name. On the search queue.
    private func albumsOfItsArtist(_ track: TrackInfo) throws -> [CatalogAlbumSummary] {
        try admit(ProcessInfo.processInfo.systemUptime, leaving: Self.searchesLeftToWhoeverTypes)
        let found = try parts.catalog.artists(matching: String(track.artist.prefix(PlayingTrackSearch.longestText)), limit: 25)
        guard let artist = PlayingTrackSearch.artist(of: track, among: found) else { return [] }
        switch albums(ofArtist: artist.artistID, leaving: Self.searchesLeftToWhoeverTypes) {
        case let .success(list): return list.albums
        // The search gave an artist the service has no list for.
        case let .failure(error) where error.code == .badRequest: return []
        case let .failure(error): throw error
        }
    }

    /// Remembers the cover found for a track. False for an address that is not of a cover of
    /// Apple's, of which nothing is remembered. From any queue.
    private func keepCover(of track: TrackInfo, albumID: Int, address: String) -> Bool {
        guard CoverAddress.sized(address, side: 600) != nil else { return false }
        coverLock.lock()
        knownCovers.remember(title: track.title, album: track.album, albumID: albumID, address: address)
        coverLock.unlock()
        return true
    }

    /// The cover at `address` as a JPEG of `side` pixels, from what was fetched before at that size
    /// or a larger one, or from Apple's image host. It waits for the host, so it is not for Music's
    /// queue.
    private func cover(at address: String, side: Int) throws -> Data {
        let pixels = CoverAddress.pixels(for: side)
        coverLock.lock()
        let kept = fetchedCovers.picture(address, side: pixels)?.data
        coverLock.unlock()
        let data: Data
        if let kept {
            data = kept
        } else {
            guard let covers = parts.covers else { throw CoverAddress.Failure.notApples }
            data = try covers.cover(at: address, side: side)
            coverLock.lock()
            fetchedCovers.keep(data, key: address, side: pixels, at: Clocks.continuous())
            coverLock.unlock()
        }
        guard let jpeg = ArtworkScaler.jpeg(from: data, side: side) else { throw CoverAddress.Failure.notAPicture }
        return jpeg
    }

    /// Why a cover did not come, for the helper's log. It has no address and no name in it.
    private static func words(for error: any Error) -> String {
        switch error as? CoverAddress.Failure {
        case let .status(number): "it answered \(number)"
        case .notAPicture: "what came is no picture"
        case .notApples: "the address is not one of its covers"
        case .noAnswer, nil: "it did not answer"
        }
    }

    private func admit(_ now: Double, leaving spare: Int = 0) throws {
        if let wait = limiter.admit(at: now, leaving: spare) {
            throw RemoteError(.searchLimited, "Too many searches in a short time.", retryAfter: wait)
        }
    }
}
