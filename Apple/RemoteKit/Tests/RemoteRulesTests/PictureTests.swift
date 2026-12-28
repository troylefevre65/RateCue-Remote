// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteRules

@Suite struct PictureTests {
    private final class Sent { var askings: [PictureWatch.Asking] = [] }

    /// One asking as a test names it: the track, and which asking of it this is.
    private struct Step: Equatable {
        let of: PictureWatch.Of
        let attempt: Int

        init(_ of: PictureWatch.Of, _ attempt: Int) {
            self.of = of
            self.attempt = attempt
        }
    }

    private let clock = HandClock()
    private let sent = Sent()
    private let watch: PictureWatch
    private var asked: [PictureWatch.Asking] { sent.askings }

    init() { watch = PictureWatch(clock: clock) { [sent] in sent.askings.append($0) } }

    private let takeFive = PictureWatch.Of(ref: "track-1", title: "Take Five", artist: "The Dave Brubeck Quartet", album: "Time Out")
    private let blueRondo = PictureWatch.Of(ref: "track-2", title: "Blue Rondo À la Turk", artist: "The Dave Brubeck Quartet", album: "Time Out")
    private let silver = PictureWatch.Of(ref: "track-3", title: "Silver, Blue & Gold", artist: "Bad Company", album: "Run With the Pack")

    private let timeOut = 11
    private let runWithThePack = 22

    /// What was asked, in order: each track and which asking of it.
    private var askings: [Step] { asked.map { Step($0.of, $0.attempt) } }

    /// The helper answers the asking last made. With no mark, it gave no picture or did not answer.
    @discardableResult
    private func answer(_ mark: Int?) -> Bool { watch.answered(asked.last!, mark: mark) }

    private func named(_ ref: String, _ of: PictureWatch.Of) -> PictureWatch.Of {
        PictureWatch.Of(ref: ref, title: of.title, artist: of.artist, album: of.album)
    }

    @Test func aNewTrackIsAskedAboutAtOnceAndItsPictureShown() {
        #expect(watch.track(takeFive) == .goes)
        #expect(askings == [Step(takeFive, 0)])
        #expect(answer(timeOut))
        // The same state again asks nothing more.
        #expect(watch.track(takeFive) == .stays)
        #expect(asked.count == 1)
    }

    @Test func itIsAskedAboutTwiceMoreAndThenLeftAlone() {
        watch.track(takeFive)
        answer(timeOut)
        clock.pass(PictureWatch.again[0])
        #expect(askings.last == Step(takeFive, 1))
        // The same picture again is not shown again.
        #expect(!answer(timeOut))
        clock.pass(PictureWatch.again[1])
        #expect(askings.last == Step(takeFive, 2))
        #expect(!answer(timeOut))
        clock.pass(60_000)
        #expect(asked.count == 3)
    }

    @Test func aPictureThatComesLateIsShownWhenItComes() {
        watch.track(takeFive)
        #expect(!answer(nil))
        clock.pass(PictureWatch.again[0])
        #expect(answer(timeOut))
    }

    @Test func theNextTrackOfAnAlbumKeepsTheAlbumsPicture() {
        watch.track(takeFive)
        answer(timeOut)
        // The picture does not go between two tracks of an album. The helper is asked all the same.
        #expect(watch.track(blueRondo) == .returns)
        #expect(askings.last == Step(blueRondo, 0))
        // The same picture, given for the new track, is not shown again.
        #expect(!answer(timeOut))
    }

    @Test func aTrackOfTheAlbumWithAPictureOfItsOwnIsShownThatOneWhenItComes() {
        watch.track(takeFive)
        answer(timeOut)
        #expect(watch.track(blueRondo) == .returns)
        let itsOwn = 33
        #expect(answer(itsOwn))
        // Take Five again has the album's last picture until its own is given, and then its own.
        #expect(watch.track(takeFive) == .returns)
        #expect(answer(timeOut))
    }

    @Test func wokenOnALaterTrackOfTheAlbumThePictureIsThereThoughTheHelperHasNone() {
        watch.track(takeFive)
        answer(timeOut)
        // The device sleeps: the connection goes, and comes back three tracks on.
        #expect(watch.track(nil) == .goes)
        watch.anew()
        #expect(watch.track(blueRondo) == .returns)
        // The helper has no picture for a track that was playing before it was asked.
        #expect(!answer(nil))
        clock.pass(PictureWatch.again[0])
        #expect(!answer(nil))
        clock.pass(PictureWatch.again[1])
        #expect(!answer(nil))
        // The album's picture is on show, so the track is not asked about any more.
        clock.pass(600_000)
        #expect(askings == [Step(takeFive, 0), Step(blueRondo, 0), Step(blueRondo, 1), Step(blueRondo, 2)])
        #expect(watch.track(blueRondo) == .stays)
    }

    @Test func anAlbumOfTheSameNameByAnotherArtistDoesNotKeepThePicture() {
        watch.track(takeFive)
        answer(timeOut)
        let another = PictureWatch.Of(ref: "track-5", title: "Time Out", artist: "Somebody Else", album: "Time Out")
        #expect(watch.track(another) == .goes)
    }

    @Test func tracksWithNoAlbumNamedDoNotShareAPicture() {
        let one = PictureWatch.Of(ref: "track-6", title: "One", artist: "Somebody", album: "")
        let two = PictureWatch.Of(ref: "track-7", title: "Two", artist: "Somebody", album: "")
        watch.track(one)
        answer(timeOut)
        #expect(watch.track(two) == .goes)
    }

    @Test func aTrackTheHelperHasNoPictureForIsAskedAboutNowAndThenWhileItStays() {
        watch.track(silver)
        #expect(!answer(nil))
        clock.pass(PictureWatch.again[0])
        #expect(!answer(nil))
        clock.pass(PictureWatch.again[1])
        #expect(!answer(nil))
        #expect(asked.count == 3)
        // Nothing sooner than the longer wait.
        clock.pass(PictureWatch.later - 1)
        #expect(asked.count == 3)
        clock.pass(1)
        #expect(askings.last == Step(silver, 3))
        #expect(!answer(nil))
        clock.pass(PictureWatch.later)
        #expect(askings.last == Step(silver, 4))
        // Music has come to have one. It is shown, and the asking ends.
        #expect(answer(runWithThePack))
        clock.pass(600_000)
        #expect(asked.count == 5)
    }

    @Test func aTrackThatNeverHasAPictureIsNotAskedAboutForEver() {
        watch.track(silver)
        for _ in 0..<60 {
            #expect(!answer(nil))
            clock.pass(PictureWatch.later)
        }
        #expect(asked.count == PictureWatch.most)
        // A new connection begins the count again.
        watch.track(nil)
        watch.anew()
        #expect(watch.track(silver) == .goes)
        #expect(askings.last == Step(silver, 0))
    }

    @Test func aTrackWithNoPictureThatIsGoneForAMomentIsNotAskedAboutSooner() {
        watch.track(silver)
        #expect(!answer(nil))
        clock.pass(PictureWatch.again[0])
        #expect(!answer(nil))
        clock.pass(PictureWatch.again[1])
        #expect(!answer(nil))
        // The state comes without its track and with it again, as it does when Music is slow.
        watch.track(nil)
        #expect(watch.track(silver) == .goes)
        #expect(asked.count == 3)
        clock.pass(PictureWatch.later)
        #expect(askings.last == Step(silver, 3))
    }

    @Test func thePictureOfTheAlbumBeforeIsNotShownForANewAlbum() {
        watch.track(takeFive)
        answer(timeOut)
        #expect(watch.track(silver) == .goes)
        // Music has not caught up: the helper gives the picture it gave before.
        #expect(!answer(timeOut))
        clock.pass(PictureWatch.again[0])
        #expect(answer(runWithThePack))
    }

    @Test func thePictureOfTheAlbumBeforeIsNeverShownForAnotherAlbumHoweverOftenItIsGiven() {
        watch.track(takeFive)
        answer(timeOut)
        watch.track(silver)
        #expect(!answer(timeOut))
        clock.pass(PictureWatch.again[0])
        #expect(!answer(timeOut))
        clock.pass(PictureWatch.again[1])
        #expect(!answer(timeOut))
        // Nor for the album after that one.
        let candyman = PictureWatch.Of(ref: "track-4", title: "You're Goin' Miss Your Candyman", artist: "Terry Callier", album: "What Color Is Love")
        watch.track(candyman)
        #expect(!answer(timeOut))
        // Back on its own album it is there at once, before the helper has been heard.
        #expect(watch.track(blueRondo) == .returns)
        #expect(!answer(timeOut))
    }

    @Test func aPictureThatChangesUnderTheSameNameReplacesTheFirst() {
        watch.track(silver)
        // Nothing was shown before it, so the first picture given is taken.
        #expect(answer(timeOut))
        clock.pass(PictureWatch.again[0])
        #expect(answer(runWithThePack))
    }

    @Test func aTrackWhoseWordsChangeUnderTheSameNameIsAskedAboutAnew() {
        watch.track(takeFive)
        answer(timeOut)
        let sameName = named(takeFive.ref, silver)
        #expect(watch.track(sameName) == .goes)
        #expect(askings.last == Step(sameName, 0))
    }

    @Test func anAnswerForATrackThatHasGoneIsDropped() {
        watch.track(takeFive)
        let forTakeFive = asked.last!
        watch.track(silver)
        #expect(!watch.answered(forTakeFive, mark: timeOut))
        // And the track that has gone is not asked about again.
        clock.pass(60_000)
        #expect(askings == [Step(takeFive, 0), Step(silver, 0)])
    }

    @Test func withNoAnswerItIsAskedAboutAgainAsIfNoPictureHadCome() {
        watch.track(takeFive)
        #expect(!answer(nil))
        #expect(asked.count == 1)
        clock.pass(PictureWatch.again[0])
        #expect(askings == [Step(takeFive, 0), Step(takeFive, 1)])
        #expect(answer(timeOut))
    }

    @Test func withNoTrackNothingIsShownOrAsked() {
        watch.track(takeFive)
        answer(timeOut)
        #expect(watch.track(nil) == .goes)
        clock.pass(60_000)
        #expect(asked.count == 1)
    }

    @Test func aTrackThatIsGoneForAMomentHasItsPictureBackAndIsNotAskedAboutFromTheStart() {
        watch.track(takeFive)
        answer(timeOut)
        // The helper's state comes without its track, and then with it.
        #expect(watch.track(nil) == .goes)
        #expect(watch.track(takeFive) == .returns)
        #expect(asked.count == 1)
        // The askings go on from where they were.
        clock.pass(PictureWatch.again[0])
        #expect(askings.last == Step(takeFive, 1))
        #expect(!answer(timeOut))
        clock.pass(PictureWatch.again[1])
        #expect(askings.last == Step(takeFive, 2))
        #expect(!answer(timeOut))
        // With all three made, the track coming and going asks nothing.
        watch.track(nil)
        #expect(watch.track(takeFive) == .returns)
        clock.pass(60_000)
        #expect(asked.count == 3)
    }

    @Test func howeverOftenATrackComesAndGoesItIsAskedAboutThreeTimes() {
        watch.track(takeFive)
        answer(timeOut)
        // Each asking after the first is still unanswered when the track goes, as with a Music that
        // takes ten seconds over a picture.
        for _ in 0..<5 {
            clock.pass(PictureWatch.again.last!)
            let unanswered = asked.last!
            watch.track(nil)
            #expect(!watch.answered(unanswered, mark: timeOut))
            #expect(watch.track(takeFive) == .returns)
        }
        clock.pass(60_000)
        #expect(askings == [Step(takeFive, 0), Step(takeFive, 1), Step(takeFive, 2)])
    }

    @Test func aTrackThatComesBackWithNoPictureShownStaysWithoutOne() {
        watch.track(takeFive)
        #expect(!answer(nil))
        watch.track(nil)
        #expect(watch.track(takeFive) == .goes)
        #expect(asked.count == 1)
        clock.pass(PictureWatch.again[0])
        #expect(askings.last == Step(takeFive, 1))
        #expect(answer(timeOut))
    }

    @Test func aTrackWhosePictureCameTwiceTheSameIsSettledAndANewConnectionAsksNothingAboutIt() {
        watch.track(takeFive)
        answer(timeOut)
        // Once is not settled: Music can give another picture a moment later.
        #expect(watch.settled(takeFive) == nil)
        clock.pass(PictureWatch.again[0])
        #expect(!answer(timeOut))
        #expect(watch.settled(takeFive) == timeOut)
        #expect(watch.settled(blueRondo) == nil)
        // The connection goes and comes back, with the same track, as when the device has slept.
        #expect(watch.track(nil) == .goes)
        watch.anew()
        #expect(watch.track(takeFive) == .returns)
        clock.pass(600_000)
        #expect(askings == [Step(takeFive, 0), Step(takeFive, 1)])
        // And again, however often.
        watch.track(nil)
        watch.anew()
        #expect(watch.track(takeFive) == .returns)
        clock.pass(600_000)
        #expect(asked.count == 2)
        #expect(watch.settled(takeFive) == timeOut)
    }

    @Test func onItsFirstConnectionASettledTrackIsStillAskedAboutAThirdTime() {
        watch.track(takeFive)
        answer(timeOut)
        clock.pass(PictureWatch.again[0])
        answer(timeOut)
        clock.pass(PictureWatch.again[1])
        #expect(askings.last == Step(takeFive, 2))
        // Music has caught up by then: the picture that comes replaces the first, and is not settled until it has come again.
        #expect(answer(runWithThePack))
        #expect(watch.settled(takeFive) == nil)
        watch.track(nil)
        watch.anew()
        #expect(watch.track(takeFive) == .returns)
        #expect(askings.last == Step(takeFive, 0))
        #expect(!answer(runWithThePack))
        #expect(watch.settled(takeFive) == runWithThePack)
    }

    @Test func theNextTrackOfAnAlbumIsSettledByItsOwnAnswersAndThenAskedAboutNoMore() {
        watch.track(takeFive)
        answer(timeOut)
        #expect(watch.track(blueRondo) == .returns)
        // The album's picture is on show for it. That is not yet the helper's word for the track.
        #expect(watch.settled(blueRondo) == nil)
        #expect(!answer(timeOut))
        #expect(watch.settled(blueRondo) == nil)
        clock.pass(PictureWatch.again[0])
        #expect(!answer(timeOut))
        #expect(watch.settled(blueRondo) == timeOut)
        watch.track(nil)
        watch.anew()
        #expect(watch.track(blueRondo) == .returns)
        clock.pass(600_000)
        #expect(askings == [Step(takeFive, 0), Step(blueRondo, 0), Step(blueRondo, 1)])
    }

    @Test func aTrackWithNoPictureIsNeverSettled() {
        watch.track(silver)
        for _ in 0..<4 {
            #expect(!answer(nil))
            clock.pass(PictureWatch.later)
        }
        #expect(watch.settled(silver) == nil)
    }

    @Test func aPictureKeptFromBeforeTheAppWasStartedIsItsTracksWithNothingAsked() {
        watch.keep(ref: takeFive.ref, words: PictureWatch.words(of: takeFive), mark: timeOut)
        watch.anew()
        // The state comes without a track at first, and then with the track that was playing.
        #expect(watch.track(nil) == .stays)
        #expect(watch.track(takeFive) == .returns)
        clock.pass(600_000)
        #expect(asked.isEmpty)
        #expect(watch.settled(takeFive) == timeOut)
        // Nor on a later connection.
        watch.track(nil)
        watch.anew()
        #expect(watch.track(takeFive) == .returns)
        clock.pass(600_000)
        #expect(asked.isEmpty)
        // The next track of the album has the picture at once, and is asked about as any new track is.
        #expect(watch.track(blueRondo) == .returns)
        #expect(askings == [Step(blueRondo, 0)])
    }

    @Test func aPictureKeptFromBeforeIsNotShownForAnotherTrack() {
        watch.keep(ref: takeFive.ref, words: PictureWatch.words(of: takeFive), mark: timeOut)
        // Another track of the same album was not the one it was kept for. It is asked about from the start.
        #expect(watch.track(blueRondo) == .goes)
        #expect(askings.last == Step(blueRondo, 0))
        // Nor is a track with the same name for its picture and other words.
        #expect(watch.track(named(takeFive.ref, silver)) == .goes)
        // Nor one with the same words under another name.
        #expect(watch.track(named("track-9", takeFive)) == .goes)
        #expect(asked.count == 3)
    }

    @Test func theKeptPicturesTrackComingAfterATrackWithNoPictureStillHasIt() {
        watch.keep(ref: takeFive.ref, words: PictureWatch.words(of: takeFive), mark: timeOut)
        watch.track(silver)
        #expect(!answer(nil))
        // Nothing was shown meanwhile, so the picture the app has is still the kept one.
        #expect(watch.track(takeFive) == .returns)
        clock.pass(600_000)
        #expect(askings == [Step(silver, 0)])
    }

    @Test func onceAnotherPictureIsShownTheKeptOneIsNobodys() {
        watch.keep(ref: takeFive.ref, words: PictureWatch.words(of: takeFive), mark: timeOut)
        watch.track(silver)
        #expect(answer(runWithThePack))
        // The app has one picture in hand, and it is now Run With the Pack's.
        #expect(watch.track(takeFive) == .goes)
        #expect(askings.last == Step(takeFive, 0))
        #expect(answer(timeOut))
    }

    @Test func aPictureIsKeptOnlyBeforeAnyTrackWasSeenAndIsForgottenWithItsHelper() {
        watch.keep(ref: takeFive.ref, words: PictureWatch.words(of: takeFive), mark: timeOut)
        watch.forgetKept()
        #expect(watch.track(takeFive) == .goes)
        #expect(askings.last == Step(takeFive, 0))
        // With a track seen, the app is no longer starting: what it has in hand is that track's.
        watch.keep(ref: silver.ref, words: PictureWatch.words(of: silver), mark: runWithThePack)
        #expect(watch.track(silver) == .goes)
        #expect(askings.last == Step(silver, 0))
    }

    @Test func onANewConnectionATrackWhosePictureCameOnceShowsItAndIsAskedAboutFromTheStart() {
        watch.track(takeFive)
        answer(timeOut)
        clock.pass(PictureWatch.again[0])
        let old = asked.last!
        // The connection goes and comes back, with the same track.
        watch.track(nil)
        watch.anew()
        #expect(watch.track(takeFive) == .returns)
        #expect(askings.last == Step(takeFive, 0))
        // An answer to an asking made on the old connection is dropped, and starts nothing.
        #expect(!watch.answered(old, mark: runWithThePack))
        // The picture already on show is not shown again.
        #expect(!answer(timeOut))
        clock.pass(PictureWatch.again[0])
        // Music has caught up since, and the picture that comes now replaces the first.
        #expect(answer(runWithThePack))
        clock.pass(60_000)
        #expect(askings == [Step(takeFive, 0), Step(takeFive, 1), Step(takeFive, 0), Step(takeFive, 1), Step(takeFive, 2)])
    }

    @Test func aPictureThatIsDrawnLargerIsAskedForOnceMore() {
        watch.track(takeFive)
        answer(timeOut)
        clock.pass(PictureWatch.again[0])
        answer(timeOut)
        clock.pass(PictureWatch.again[1])
        answer(timeOut)
        #expect(asked.count == 3)
        watch.larger()
        #expect(asked.count == 4)
        // The same cover in another size is another picture, by its mark.
        let timeOutLarge = 12
        #expect(answer(timeOutLarge))
        clock.pass(600_000)
        #expect(asked.count == 4)
        // The next track of the album has the larger one.
        #expect(watch.track(blueRondo) == .returns)
        #expect(!answer(timeOutLarge))
    }

    @Test func aPictureThatIsNoLargerAtTheHelperIsAskedForOnceMoreAndStays() {
        watch.track(takeFive)
        answer(timeOut)
        // Before its second asking came due. That one is made now, and the third follows as ever.
        watch.larger()
        #expect(askings.last == Step(takeFive, 1))
        #expect(!answer(timeOut))
        #expect(watch.settled(takeFive) == timeOut)
        clock.pass(600_000)
        #expect(asked.count == 3)
    }

    @Test func withNoPictureOnShowNothingIsAskedForItsSize() {
        watch.larger()
        #expect(asked.isEmpty)
        watch.track(takeFive)
        answer(nil)
        watch.larger()
        #expect(asked.count == 1, "It is asked about again in a moment as it is.")
        clock.pass(PictureWatch.again[0])
        #expect(answer(timeOut))
        watch.track(nil)
        watch.larger()
        #expect(asked.count == 2)
    }

    @Test func anotherTrackBetweenMeansThePictureDoesNotReturn() {
        watch.track(takeFive)
        answer(timeOut)
        watch.track(silver)
        answer(runWithThePack)
        // Take Five again: the picture on show is Run With the Pack's, and it goes.
        #expect(watch.track(takeFive) == .goes)
        #expect(askings.last == Step(takeFive, 0))
        #expect(answer(timeOut))
    }

    @Test func aTracksWordsAreTheSameNumberInEveryRunAndAnotherForOtherWords() {
        // It is in a file that a later run of the app reads. A new number here leaves every kept picture unread.
        #expect(PictureWatch.words(of: takeFive) == -3_030_852_789_301_771_602)
        #expect(PictureWatch.words(of: named("track-9", takeFive)) == PictureWatch.words(of: takeFive))
        #expect(PictureWatch.words(of: blueRondo) != PictureWatch.words(of: takeFive))
        // What is the end of one word and what the start of the next is told apart.
        let one = PictureWatch.Of(ref: "", title: "AB", artist: "C", album: "")
        let other = PictureWatch.Of(ref: "", title: "A", artist: "BC", album: "")
        #expect(PictureWatch.words(of: one) != PictureWatch.words(of: other))
    }
}
