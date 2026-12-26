// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// The playing track's picture as the app keeps it on the device, once `PictureWatch` says it is
/// settled. A track that is still current when the app is started again then has its picture with
/// nothing asked of the helper, and so nothing asked of Music.
///
/// What is kept is the helper it came from, by the start of its certificate's fingerprint; the
/// helper's name for the picture; the track's words as one number; the picture's mark; and the
/// picture as it came. No title is written.
public struct KeptPicture: Equatable, Sendable {
    public let helper: String
    public let ref: String
    public let words: Int
    public let mark: Int
    public let picture: Data

    public init(helper: String, ref: String, words: Int, mark: Int, picture: Data) {
        self.helper = helper
        self.ref = ref
        self.words = words
        self.mark = mark
        self.picture = picture
    }

    /// What tells one picture from another: a number for what is in it. It is the `mark` that
    /// `PictureWatch` is given with an answer, and it is the same for the same picture in every run.
    public static func mark(of picture: Data) -> Int { picture.lastingHash }

    /// True when this is what would be kept for that track and that picture at that helper.
    public func isOf(helper: String, ref: String, words: Int, mark: Int) -> Bool {
        helper == self.helper && ref == self.ref && words == self.words && mark == self.mark
    }

    /// What the file holds. A number is eight bytes, the highest first. Each text and the picture have
    /// the number of their bytes before them.
    public func written() -> Data {
        var file = Data(capacity: picture.count + 128)
        func add(_ number: Int) { withUnsafeBytes(of: Int64(number).bigEndian) { file.append(contentsOf: $0) } }
        func add(_ bytes: Data) {
            add(bytes.count)
            file.append(bytes)
        }
        add(Self.form)
        add(Data(helper.utf8))
        add(Data(ref.utf8))
        add(words)
        add(mark)
        add(picture)
        return file
    }

    /// Reads what `written` wrote. Nil for a file of another helper, for one that is cut short or has
    /// more in it than was written, and for one whose picture is not the one its mark tells of.
    public init?(reading file: Data, helper: String) {
        guard file.count <= Self.most else { return nil }
        var rest = file
        func take(_ count: Int) -> Data? {
            guard (0...rest.count).contains(count) else { return nil }
            defer { rest = rest.dropFirst(count) }
            return rest.prefix(count)
        }
        func number() -> Int? { take(8).map { $0.reduce(0) { $0 << 8 | Int($1) } } }
        func bytes() -> Data? { number().flatMap(take) }
        guard number() == Self.form, bytes() == Data(helper.utf8), let ref = bytes(), let words = number(), let mark = number(),
              let picture = bytes(), !picture.isEmpty, rest.isEmpty, Self.mark(of: picture) == mark else { return nil }
        self.init(helper: helper, ref: String(decoding: ref, as: UTF8.self), words: words, mark: mark, picture: Data(picture))
    }

    /// The largest file that is read. The heaviest cover met at the largest size the helper gives was a
    /// fifth of this.
    public static let most = 4 * 1_024 * 1_024

    /// The first number of a file, for its form. A file of another form is not read.
    private static let form = 1
}
