// SPDX-License-Identifier: GPL-3.0-only
import Darwin
import Foundation

/// One request over HTTP to a program on this same Mac, which never leaves it: the address is the
/// loopback's own, and cannot be another.
public enum Loopback {
    public struct Answer: Equatable, Sendable {
        public let status: Int
        public let body: Data
    }

    public enum Failure: Error, Equatable {
        /// Nothing took the connection at that port.
        case noConnection
        /// What was there gave no whole answer in the time.
        case noAnswer
        /// The answer was not HTTP, or was longer than is read.
        case unreadable
    }

    /// The most that is read of an answer, unless more is asked for. A picture of 1200 by 1200 pixels
    /// comes from Music as a PNG, which can have nearly 6 MB.
    public static let mostBytes = 8 * 1_024 * 1_024

    /// Asks the program that listens on `port` of this Mac for `path`, and waits `within` seconds at
    /// most for all of the answer, of which it reads `most` bytes at most.
    public static func get(
        port: UInt16, path: String, headers: [String: String] = [:], within: Double = 3, most: Int = Loopback.mostBytes
    ) throws -> Answer {
        let deadline = ProcessInfo.processInfo.systemUptime + within
        let descriptor = socket(AF_INET, SOCK_STREAM, 0)
        guard descriptor >= 0 else { throw Failure.noConnection }
        defer { close(descriptor) }
        var yes: Int32 = 1
        // A program that goes away while it is written to is an error here, and not a signal that ends the helper.
        setsockopt(descriptor, SOL_SOCKET, SO_NOSIGPIPE, &yes, socklen_t(MemoryLayout<Int32>.size))
        _ = fcntl(descriptor, F_SETFD, FD_CLOEXEC)

        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        address.sin_addr.s_addr = INADDR_LOOPBACK.bigEndian
        // On the loopback a connection is made or refused at once.
        let connected = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        guard connected == 0 else { throw Failure.noConnection }

        var request = "GET \(path) HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\nAccept: */*\r\nConnection: close\r\n"
        for (name, value) in headers.sorted(by: { $0.key < $1.key }) { request += "\(name): \(value)\r\n" }
        var toSend = ArraySlice(Array((request + "\r\n").utf8))
        while !toSend.isEmpty {
            try wait(for: descriptor, toWrite: true, until: deadline)
            let sent = toSend.withUnsafeBytes { write(descriptor, $0.baseAddress, $0.count) }
            if sent > 0 { toSend = toSend.dropFirst(sent) } else if errno != EINTR && errno != EAGAIN { throw Failure.noAnswer }
        }

        var received = Data()
        var buffer = [UInt8](repeating: 0, count: 64 * 1_024)
        while true {
            // The connection may stay open after the answer, so its length says when it is whole.
            if let answer = try answer(in: received, ended: false, most: most) { return answer }
            guard received.count <= most else { throw Failure.unreadable }
            try wait(for: descriptor, toWrite: false, until: deadline)
            let count = read(descriptor, &buffer, buffer.count)
            if count > 0 {
                received.append(contentsOf: buffer[..<count])
            } else if count == 0 {
                guard let answer = try answer(in: received, ended: true, most: most) else { throw Failure.noAnswer }
                return answer
            } else if errno != EINTR && errno != EAGAIN {
                throw Failure.noAnswer
            }
        }
    }

    private static func wait(for descriptor: Int32, toWrite: Bool, until deadline: Double) throws {
        while true {
            let left = deadline - ProcessInfo.processInfo.systemUptime
            guard left > 0 else { throw Failure.noAnswer }
            var asked = pollfd(fd: descriptor, events: Int16(toWrite ? POLLOUT : POLLIN), revents: 0)
            let ready = poll(&asked, 1, Int32((left * 1_000).rounded(.up)))
            if ready > 0 { return }
            guard ready == 0 || errno == EINTR else { throw Failure.noAnswer }
        }
    }

    /// The answer in what was received, once it is whole. Nil while more is to come. `ended` says
    /// that nothing more will.
    static func answer(in received: Data, ended: Bool, most: Int = Loopback.mostBytes) throws -> Answer? {
        guard let split = received.range(of: Data("\r\n\r\n".utf8)) else {
            if ended && !received.isEmpty { throw Failure.unreadable }
            return nil
        }
        let lines = String(decoding: received[received.startIndex..<split.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")
        let first = lines[0].split(separator: " ")
        guard first.count >= 2, first[0].hasPrefix("HTTP/1."), let status = Int(first[1]) else { throw Failure.unreadable }
        let body = received[split.upperBound...]
        var length: Int?
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":"), line[..<colon].lowercased() == "content-length" else { continue }
            guard let given = Int(line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)), given >= 0 else { throw Failure.unreadable }
            length = given
        }
        if let length {
            guard length <= most else { throw Failure.unreadable }
            guard body.count >= length else {
                if ended { throw Failure.noAnswer }
                return nil
            }
            return Answer(status: status, body: Data(body.prefix(length)))
        }
        // With no length given, the end of the connection is the end of the answer.
        return ended || status == 204 ? Answer(status: status, body: Data(body)) : nil
    }

    /// The ports of TCP that a process of this account listens on. The kernel is asked, and neither
    /// the process nor the network.
    public static func portsListenedOn(by pid: pid_t) -> [UInt16] {
        let size = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
        guard size > 0 else { return [] }
        // Some may be opened between the two questions.
        var open = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(size) / MemoryLayout<proc_fdinfo>.stride + 32)
        let given = open.withUnsafeMutableBytes { proc_pidinfo(pid, PROC_PIDLISTFDS, 0, $0.baseAddress, Int32($0.count)) }
        guard given > 0 else { return [] }
        var ports: [UInt16] = []
        for file in open.prefix(Int(given) / MemoryLayout<proc_fdinfo>.stride) where file.proc_fdtype == UInt32(PROX_FDTYPE_SOCKET) {
            var info = socket_fdinfo()
            let wanted = Int32(MemoryLayout<socket_fdinfo>.size)
            guard proc_pidfdinfo(pid, file.proc_fd, PROC_PIDFDSOCKETINFO, &info, wanted) == wanted, info.psi.soi_kind == Int32(SOCKINFO_TCP) else { continue }
            let tcp = info.psi.soi_proto.pri_tcp
            guard tcp.tcpsi_state == Int32(TSI_S_LISTEN) else { continue }
            let port = UInt16(truncatingIfNeeded: tcp.tcpsi_ini.insi_lport).byteSwapped
            if port != 0, !ports.contains(port) { ports.append(port) }
        }
        return ports.sorted()
    }
}
