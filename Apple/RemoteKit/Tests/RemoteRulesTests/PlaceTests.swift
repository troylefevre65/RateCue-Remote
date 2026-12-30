// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteRules

@Suite struct PlaceTests {
    @Test func anAddressIsPlacedAsTheHelperPlacesIt() {
        // The same cases as the helper's own test of `PeerScope`.
        for address in ["127.0.0.1", "127.9.9.9", "::1", "[::1]", "::ffff:127.0.0.1"] {
            #expect(HomeNetwork.scope(address) == .thisDevice, "\(address)")
        }
        for address in [
            "10.0.0.7", "172.16.0.1", "172.31.255.255", "192.168.1.20", "169.254.3.4", "fe80::1", "fe80::1%en0", "FE80::AB:1", "febf::1", "fc00::1",
            "fd12:3456::9", "::ffff:192.168.1.20"
        ] {
            #expect(HomeNetwork.scope(address) == .home, "\(address)")
        }
        for address in [
            "8.8.8.8", "172.15.0.1", "172.32.0.1", "192.169.1.1", "11.0.0.1", "169.253.1.1", "2001:db8::1", "fec0::1", "::ffff:8.8.8.8", "::"
        ] {
            #expect(HomeNetwork.scope(address) == .outside, "\(address)")
        }
    }

    @Test func aNameIsNotAnAddressAndIsNotLookedUp() {
        for text in [
            "", "Hi-Fi-Mac.local", "example.com", "192.168.1", "192.168.1.256", "192.168.1.1.1", "192.168.-1.1", "1.2.3.4a", "0x7f.0.0.1", "1234",
            "fe80::1::zz", "localhost", "192.168.1.20:47826", "12345::1"
        ] {
            #expect(HomeNetwork.scope(text) == nil, "\(text)")
            #expect(!HomeNetwork.allows(text), "\(text)")
        }
        #expect(HomeNetwork.allows("192.168.1.20"))
        #expect(HomeNetwork.allows("127.0.0.1"))
        #expect(!HomeNetwork.allows("8.8.8.8"))
    }

    @Test func anAddressWithMoreAfterItIsAName() {
        #expect(HomeNetwork.scope("fe80::1%en0") == .home)
        // Only an address of IPv6 has a zone, and a zone is one word. Undone as a link's escapes are, the first
        // of these is a name of the internet's.
        for text in [
            "192.168.1.5%2eevil.example", "192.168.1.5%x.evil.example", "192.168.1.5%en0", "fe80::1%x.evil.example", "fe80::1%2eevil.example",
            "fe80::1%", "fe80::1%en0/x", "%en0"
        ] {
            #expect(HomeNetwork.scope(text) == nil, "\(text)")
            #expect(!HomeNetwork.allows(text), "\(text)")
        }
        // Some read a number with a zero before it by eights, and it is then another address.
        for text in ["010.0.0.7", "192.168.01.5", "192.168.1.00", "::ffff:010.0.0.7"] { #expect(HomeNetwork.scope(text) == nil, "\(text)") }
        #expect(HomeNetwork.scope("10.0.0.0") == .home)
        // An address of IPv6 has three to eight parts.
        #expect(HomeNetwork.scope("fe80:1") == nil)
        #expect(HomeNetwork.scope("fe80:1:2:3:4:5:6:7") == .home)
        #expect(HomeNetwork.scope("fe80:1:2:3:4:5:6:7:8") == nil)
        // A digit with a mark on it is no digit.
        #expect(HomeNetwork.scope("fe80::b") == .home)
        #expect(HomeNetwork.scope("fe80::b\u{301}") == nil)
        #expect(HomeNetwork.scope("192.168.1.2\u{301}") == nil)
    }

    private let helper = Fingerprint(parsing: "0123456789abcdef" + String(repeating: "0", count: 48))!

    private func place(_ host: String, _ port: Int = 47_826) -> Whereabouts.Place { .init(host: host, port: port) }

    @Test func theHelperIsLookedForByItsIdBeforeTheAddressFromPairing() {
        let whereabouts = Whereabouts(helper: helper, host: "192.168.1.20", port: 47_826)
        #expect(whereabouts.places([]) == [place("192.168.1.20")], "With nothing found, the address from pairing is tried.")

        let seen = [
            Sighting(name: "Someone else's Mac", host: "192.168.1.30", port: 47_826, id: "ffffffffffffffff"),
            Sighting(name: "A Mac whose id was not passed on", host: "192.168.1.40", port: 47_826, id: nil),
            Sighting(name: "Hi-Fi Mac", host: "192.168.1.77", port: 50_001, id: "0123456789ABCDEF")
        ]
        #expect(
            whereabouts.places(seen) == [place("192.168.1.77", 50_001), place("192.168.1.40"), place("192.168.1.20")],
            "The helper's own id first, one that could not be read next, the kept address last, and never another helper."
        )
    }

    @Test func eachTryMovesOnAndAPlaceThatAnsweredIsKept() {
        let whereabouts = Whereabouts(helper: helper, host: "192.168.1.20", port: 47_826)
        let seen = [Sighting(name: "Hi-Fi Mac", host: "192.168.1.77", port: 47_826, id: helper.id)]
        #expect(whereabouts.next(seen) == place("192.168.1.77"))
        #expect(whereabouts.next(seen) == place("192.168.1.20"))
        #expect(whereabouts.next(seen) == place("192.168.1.77"), "Round again.")
        #expect(whereabouts.reached() == place("192.168.1.77"))
        #expect(whereabouts.kept == place("192.168.1.77"), "The address that answered replaces the one from pairing.")
        #expect(whereabouts.places([]) == [place("192.168.1.77")])
        #expect(whereabouts.next([]) == place("192.168.1.77"))
    }

    @Test func eachPlaceIsTriedOnceARoundAndTheNextSearchStartsFromTheTop() {
        let whereabouts = Whereabouts(helper: helper, host: "192.168.1.77", port: 47_826)
        let seen = [
            Sighting(name: "Hi-Fi Mac", host: "192.168.1.77", port: 47_826, id: helper.id),
            Sighting(name: "A Mac whose id was not passed on", host: "192.168.1.40", port: 47_826, id: nil)
        ]
        #expect(whereabouts.places(seen) == [place("192.168.1.77"), place("192.168.1.40")], "Found where it was kept, it is one place.")
        #expect(whereabouts.next(seen) == place("192.168.1.77"))
        whereabouts.reached()
        #expect(whereabouts.next(seen) == place("192.168.1.77"))
    }

    @Test func aHelperSeenAtANewAddressIsTriedThereNext() {
        let whereabouts = Whereabouts(helper: helper, host: "192.168.1.20", port: 47_826)
        #expect(whereabouts.next([]) == place("192.168.1.20"))
        // Bonjour shows it, elsewhere than it was at pairing. The old address has had its try.
        let found = [Sighting(name: "Hi-Fi Mac", host: "192.168.1.77", port: 47_826, id: helper.id)]
        #expect(whereabouts.next(found) == place("192.168.1.77"))
        // And elsewhere again, in the middle of a round.
        let moved = [Sighting(name: "Hi-Fi Mac", host: "192.168.1.78", port: 47_826, id: helper.id)]
        #expect(whereabouts.next(moved) == place("192.168.1.78"))
        #expect(whereabouts.next(moved) == place("192.168.1.78"), "Every place has had its try, and the round begins anew.")
        #expect(whereabouts.next(moved) == place("192.168.1.20"))
    }

    @Test func aHelperThatCannotBeReachedIsLookedForAnewAtEveryEighthTry() {
        let whereabouts = Whereabouts(helper: helper, host: "192.168.1.20", port: 47_826)
        // The Mac has another address since it was seen, and nobody was told.
        let seen = [Sighting(name: "Hi-Fi Mac", host: "192.168.1.77", port: 47_826, id: helper.id)]
        #expect(!whereabouts.worthLookingAnew, "Nothing was tried yet.")
        func anew(in tries: ClosedRange<Int>) -> [Int] {
            tries.filter { _ in
                _ = whereabouts.next(seen)
                return whereabouts.worthLookingAnew
            }
        }
        #expect(anew(in: 1...24) == [8, 16, 24])

        // One answer, and the tries are counted from there.
        _ = whereabouts.next(seen)
        whereabouts.reached()
        #expect(!whereabouts.worthLookingAnew)
        #expect(anew(in: 1...15) == [8])
    }

    @Test func theFirstHelperFoundIsNotTakenForAChoiceOnceThereIsAnother() {
        let upstairs = Sighting(name: "Mac upstairs", host: "192.168.1.20", port: 47_826, id: "aaaaaaaaaaaaaaaa")
        let downstairs = Sighting(name: "Mac downstairs", host: "192.168.1.30", port: 47_826, id: "bbbbbbbbbbbbbbbb")
        #expect(Whereabouts.picked([], chosen: nil) == nil)
        #expect(Whereabouts.picked([upstairs], chosen: nil) == upstairs, "The only one there is needs no choosing.")
        #expect(Whereabouts.picked([downstairs, upstairs], chosen: nil) == nil)
        #expect(Whereabouts.picked([downstairs, upstairs], chosen: "Mac downstairs") == downstairs)
        // The one that was chosen is gone, and the code is not that of the one that is left.
        #expect(Whereabouts.picked([upstairs], chosen: "Mac downstairs") == nil)
    }

    @Test func anAddressOutsideTheHomeNetworkIsNeverTried() {
        let abroad = Whereabouts(helper: helper, host: "203.0.113.9", port: 47_826)
        #expect(abroad.places([]) == [])
        #expect(abroad.next([]) == nil)
        #expect(abroad.reached() == nil)
        let seen = ["8.8.8.8", "Hi-Fi-Mac.local"].map { Sighting(name: "Hi-Fi Mac", host: $0, port: 47_826, id: helper.id) }
        #expect(abroad.places(seen) == [], "Neither a public address nor a name is tried, whoever advertises it.")
        #expect(Whereabouts(helper: helper, host: "192.168.1.20", port: 0).places([]) == [])
    }

    private func state(
        running: Bool = true, allowed: Bool = true, player: Player = .playing, volume: Int? = 100, track: Bool = true,
        format: RemoteState.Format = .init(available: true), notices: [String] = []
    ) -> RemoteState {
        RemoteState(
            atMillis: 0, music: .init(running: running, allowed: allowed, player: player, volume: volume),
            track: track ? .init(
                title: "Take Five", artist: "The Dave Brubeck Quartet", album: "Time Out", duration: 328.8, position: 12.5, positionAtMillis: 0,
                fromCatalog: true, artwork: "track-1"
            ) : nil,
            format: format, notices: notices
        )
    }

    @Test func theAppSaysWhatStateItsConnectionIsIn() {
        #expect(Says.link(.looking(failures: 0, why: nil), helper: "Hi-Fi Mac") == "Looking for the helper…")
        #expect(Says.link(.looking(failures: 3, why: nil), helper: "Hi-Fi Mac") == "The helper cannot be reached. Looking for it…")
        #expect(Says.link(.looking(failures: 1, why: "The helper has stopped."), helper: "Hi-Fi Mac") == "The helper has stopped. Looking for it…")
        #expect(Says.link(.connected(helperVersion: "0.2.0"), helper: "Hi-Fi Mac") == "Connected to Hi-Fi Mac.")
        #expect(Says.link(.connected(helperVersion: "0.2.0"), helper: nil) == "Connected.")
        #expect(Says.link(.removed, helper: "Hi-Fi Mac").hasPrefix("This remote was removed at the Mac."))
        #expect(
            Says.link(.unsupported(helperSpeaks: [1, 2]), helper: "Hi-Fi Mac")
                == "The helper speaks protocol 1, 2 and this app speaks 0. One of the two has to be updated."
        )
    }

    @Test func theAppSaysWhyThereIsNoTrackAndWhyThereIsNoFormat() {
        #expect(Says.noTrack(state()) == nil)
        #expect(Says.noTrack(state(running: false, track: false)) == "Music is not open on the Mac.")
        #expect(Says.noTrack(state(allowed: false, track: false))?.hasPrefix("macOS has not let the helper control Music.") == true)
        #expect(Says.noTrack(state(player: .stopped, track: false)) == "Nothing is playing.")
        #expect(Says.noTrack(state(track: false, notices: [Notices.musicNotAnswering])) == "Music is not answering the helper.")
        // Soon after it was closed it is starting. Of any other state, that says nothing.
        #expect(Says.noTrack(state(track: false, notices: [Notices.musicNotAnswering]), sinceClosed: 179_999) == Says.musicStarting)
        #expect(Says.noTrack(state(track: false, notices: [Notices.musicNotAnswering]), sinceClosed: 180_000) == "Music is not answering the helper.")
        #expect(Says.noTrack(state(player: .stopped, track: false), sinceClosed: 0) == "Nothing is playing.")
        #expect(Says.noTrack(state(running: false, track: false), sinceClosed: 0) == "Music is not open on the Mac.")
        #expect(Says.noTrack(state(), sinceClosed: 0) == nil)
        #expect(Says.noTrack(state(player: .paused, track: false, notices: [Notices.musicNotResponding])) == "Music is paused with nothing loaded.")

        #expect(Says.noFormat(state()) == nil)
        #expect(
            Says.noFormat(state(format: .none))?.hasPrefix("RateCue is not running on the Mac, or its status is more than five seconds old.") == true
        )
    }

    @Test func aFormatThatIsAbsentBecauseMusicIsNotPlayingIsSaidToBeThat() {
        // RateCue runs and gives no format: while Music plays, RateCue's own words say why.
        #expect(Says.idleFormat(state()) == nil)
        #expect(Says.idleFormat(state(player: .paused)) == "RateCue gives a format while a track plays.")
        #expect(Says.idleFormat(state(player: .stopped, track: false)) == "RateCue gives a format while a track plays.")
        // RateCue not running is said in another place, and a format that is there needs no reason.
        #expect(Says.idleFormat(state(player: .paused, format: .none)) == nil)
        #expect(Says.idleFormat(state(player: .paused, format: .init(available: true, text: "96 kHz / 24-bit"))) == nil)
    }

    @Test func everyNoticeOfTheProtocolIsPutInWords() {
        let low = state(volume: 70, notices: [Notices.musicVolumeBelowFull])
        #expect(Says.notice(Notices.musicVolumeBelowFull, low) == "Music's digital volume is at 70%.")
        #expect(Says.notice(Notices.musicVolumeZero, state(volume: 0))?.contains("will not start playing") == true)
        #expect(Says.isAboutVolume(Notices.musicVolumeBelowFull))
        #expect(Says.isAboutVolume(Notices.musicVolumeZero))
        #expect(!Says.isAboutVolume(Notices.logHelperNotRunning))
        #expect(
            Says.notice(Notices.logHelperNotRunning, state()) == "RateCue's log helper is not running. No records arrive, so formats stay estimates."
        )
        #expect(Says.notice(Notices.otherRateSwitcher, state())?.hasPrefix("Another program that switches the sample rate") == true)
        #expect(Says.notice(Notices.musicNotResponding, state())?.hasPrefix("Music is paused with nothing loaded") == true)
        // Said where the format would be, and where the track would be, and so not twice.
        #expect(Says.notice(Notices.rateCueNotRunning, state(format: .none)) == nil)
        #expect(Says.notice(Notices.musicNotAnswering, state(track: false)) == nil)
        #expect(Says.notice(Notices.musicNotAnswering, state()) == "Music is not answering the helper.")
        // An alert in Music is said in the helper's words for it, with a track on show or with none.
        let alert = "Music is showing a message on the Mac's screen, and plays nothing until it is answered there."
        #expect(Says.notice(Notices.musicShowsAlert, state()) == alert)
        #expect(Says.notice(Notices.musicShowsAlert, state(track: false)) == alert)
        #expect(!Says.isAboutVolume(Notices.musicShowsAlert))
        // One of a later version of the protocol is not passed over in silence.
        #expect(Says.notice("somethingNew", state()) == "The helper gives a notice this version of the app does not know: somethingNew.")
        // Every notice the protocol lists is known here.
        for notice in [
            Notices.musicVolumeBelowFull, Notices.musicVolumeZero, Notices.musicNotResponding, Notices.otherRateSwitcher, Notices.logHelperNotRunning,
            Notices.musicShowsAlert
        ] {
            #expect(Says.notice(notice, state())?.contains("does not know") == false, "\(notice)")
        }
    }

    @Test func musicsStateIsNamed() {
        #expect(Says.player(state()) == "Playing")
        #expect(Says.player(state(player: .paused)) == "Paused")
        #expect(Says.player(state(player: .stopped)) == "Stopped")
        #expect(Says.player(state(running: false)) == "Not open")
        #expect(Says.player(state(allowed: false)) == "Not allowed to be controlled")
        #expect(Says.player(state(player: .stopped, notices: [Notices.musicNotAnswering])) == "Not answering the helper")
    }
}
