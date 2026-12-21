// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RemoteCore

@Suite struct MusicRefusalTests {
    @Test func aCommandAppleScriptRefusedIsSentAgainOnlyWhileMusicsProcessLives() {
        var follower = MusicProcessFollower()
        // Nothing is known of Music yet: a refusal stands.
        #expect(!follower.shouldSendAgain(afterRefusals: 1, isMusic: { _ in true }))

        let found = follower.isRunning(lookup: 1934, isMusic: { _ in true })
        #expect(found)
        // Music's process is alive, so AppleScript's look was wrong, and the command goes again.
        #expect(follower.shouldSendAgain(afterRefusals: 1, isMusic: { $0 == 1934 }))
        #expect(follower.shouldSendAgain(afterRefusals: 2, isMusic: { $0 == 1934 }))
        // Not without end.
        #expect(!follower.shouldSendAgain(afterRefusals: 3, isMusic: { $0 == 1934 }))
        // Music has quit: the refusal was right, and nothing is sent that could open it again.
        #expect(!follower.shouldSendAgain(afterRefusals: 1, isMusic: { _ in false }))
    }
}

@Suite struct MusicProcessTests {
    @Test func musicInTheListIsRunning() {
        var follower = MusicProcessFollower()
        let running = follower.isRunning(lookup: 1215, isMusic: { _ in false })
        #expect(running)
        #expect(follower.processID == 1215)
        #expect(follower.emptyLooks == 0)
    }

    @Test func anEmptyLookWhileMusicRunsIsNotMusicQuitting() {
        // As on the Hi-Fi Mac on Dec 21, 2026: the list left Music out for one look, mid-sequence.
        var follower = MusicProcessFollower()
        _ = follower.isRunning(lookup: 1215, isMusic: { _ in true })
        var asked: [Int32] = []
        let first = follower.isRunning(lookup: nil, isMusic: { asked.append($0); return true })
        #expect(first)
        #expect(asked == [1215])
        #expect(follower.emptyLooks == 1)
        let second = follower.isRunning(lookup: nil, isMusic: { _ in true })
        #expect(second)
        #expect(follower.emptyLooks == 2)
        // The list has it again.
        let third = follower.isRunning(lookup: 1215, isMusic: { _ in true })
        #expect(third)
        #expect(follower.emptyLooks == 0)
    }

    @Test func musicThatHasQuitIsNotRunning() {
        var follower = MusicProcessFollower()
        _ = follower.isRunning(lookup: 1215, isMusic: { _ in true })
        let afterQuit = follower.isRunning(lookup: nil, isMusic: { _ in false })
        #expect(!afterQuit)
        #expect(follower.processID == nil)
        // Once forgotten, the process is not asked about again.
        var asked = 0
        let later = follower.isRunning(lookup: nil, isMusic: { _ in asked += 1; return true })
        #expect(!later)
        #expect(asked == 0)
    }

    @Test func withNoMusicEverFoundAnEmptyLookIsNotRunning() {
        var follower = MusicProcessFollower()
        let running = follower.isRunning(lookup: nil, isMusic: { _ in true })
        #expect(!running)
    }

    @Test func aMusicStartedAgainIsFollowedByItsNewProcess() {
        var follower = MusicProcessFollower()
        _ = follower.isRunning(lookup: 1215, isMusic: { _ in true })
        let running = follower.isRunning(lookup: 4402, isMusic: { _ in true })
        #expect(running)
        #expect(follower.processID == 4402)
    }
}
