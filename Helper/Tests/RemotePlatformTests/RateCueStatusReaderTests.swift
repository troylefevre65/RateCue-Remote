// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RemotePlatform

/// Who wrote a status of RateCue's, and whether it is trusted: with a list of running applications that leaves RateCue out for a
/// moment, as macOS's did on the Hi-Fi Mac on Dec 27, 2026, while the kernel had its process.
@Suite struct RateCueStatusReaderTests {
    static let written = ISO8601DateFormatter().date(from: "2026-12-27T11:25:41Z")!

    /// A reader of a status that process 8756 wrote, and whom it asks about that process.
    private final class Asked: @unchecked Sendable { var list: [Int32] = [], kernel: [Int32] = [] }

    private func read(listed: String?, runs: Bool, after age: Double = 1) throws -> (rate: Int?, asked: Asked) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("status-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("menu-status.json")
        try Data("""
            {"schemaVersion": 2, "snapshotAt": "2026-12-27T11:25:41Z", "processIdentifier": 8756, "displayRateHz": 44100,
             "displayBitDepth": 16, "certaintyLevel": "decoderConfirmed", "deviceRateHz": 44100, "deviceBitDepth": 16}
            """.utf8).write(to: file)
        let asked = Asked()
        var reader = RateCueStatusReader(url: file)
        reader.listed = { asked.list.append($0); return listed }
        reader.runsRateCue = { asked.kernel.append($0); return runs }
        return (reader.read(now: Self.written.addingTimeInterval(age))?.rateHz, asked)
    }

    @Test func aRateCueInTheListIsRead() throws {
        let (rate, asked) = try read(listed: "org.ratecue.RateCue", runs: false)
        #expect(rate == 44100)
        #expect(asked.list == [8756])
        #expect(asked.kernel.isEmpty)
    }

    @Test func aRateCueThatTheListLeavesOutForAMomentIsReadAllTheSame() throws {
        let (rate, asked) = try read(listed: nil, runs: true)
        #expect(rate == 44100)
        #expect(asked.kernel == [8756])
    }

    @Test func aRateCueThatHasQuitIsNotRunning() throws {
        // Its last status is a second old, and its process is gone.
        let (rate, asked) = try read(listed: nil, runs: false)
        #expect(rate == nil)
        #expect(asked.kernel == [8756])
    }

    @Test func anotherApplicationAtItsNumberIsNotRateCue() throws {
        let (rate, asked) = try read(listed: "org.example.Another", runs: true)
        #expect(rate == nil)
        #expect(asked.kernel.isEmpty)
    }

    @Test func anOldStatusIsNotReadWhoeverRuns() throws {
        #expect(try read(listed: "org.ratecue.RateCue", runs: true, after: 6).rate == nil)
        #expect(try read(listed: nil, runs: true, after: 6).rate == nil)
    }

    @Test func theKernelSaysWhatAProcessRunsAndNothingOfOneThatIsGone() throws {
        let running = Process()
        running.executableURL = URL(fileURLWithPath: "/bin/sleep")
        running.arguments = ["20"]
        try running.run()
        let process = running.processIdentifier
        #expect(RunningProgram.runs(process, "/bin/sleep"))
        #expect(!RunningProgram.runs(process, "/RateCue.app/Contents/MacOS/RateCue"))
        running.terminate()
        running.waitUntilExit()
        #expect(!RunningProgram.runs(process, "/bin/sleep"))
        // No process has these numbers, and the end of a path that is not there is not looked for.
        #expect(!RunningProgram.runs(0, ""))
        #expect(!RunningProgram.runs(-1, ""))
    }
}
