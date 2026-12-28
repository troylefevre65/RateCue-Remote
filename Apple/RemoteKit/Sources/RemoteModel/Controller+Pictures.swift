// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteRules

/// The picture of the playing track, and the covers of a list's lines.
extension Controller {
    private static let chosenFile = "chosen"
    private static let playingFile = "playing"
    private static let playlistsFile = "playlists"

    /// The app was started: what it kept of the helper it is paired with is taken up. What cannot be read is
    /// done without.
    func readWhatWasKept() {
        guard let mark = pairing?.mark else { return }
        if let text = keeper.read(Self.chosenFile, most: 256 * 1_024).map({ String(decoding: $0, as: UTF8.self) }), text.hasPrefix(mark + "\n") {
            chosen.read(String(text.dropFirst(mark.count + 1)))
        }
        // A track that is still current when the app is started again has its picture with nothing asked of the
        // helper, and so nothing asked of Music.
        if let kept = keeper.read(Self.playingFile, most: KeptPicture.most).flatMap({ KeptPicture(reading: $0, helper: mark) }), let picture = Picture(kept.picture) {
            lastPicture = picture
            lastSize = max(picture.image.width, picture.image.height)
            playingKept = kept
            pictures.keep(ref: kept.ref, words: kept.words, mark: kept.mark)
        }
        if let text = keeper.read(Self.playlistsFile, most: KeptPlaylists.most).map({ String(decoding: $0, as: UTF8.self) }),
           let kept = KeptPlaylists(parsing: text, helper: mark) {
            playlists = kept.lines
            playlistsCame = kept.cameAt
        }
    }

    func forgetThePictures() {
        chosen.forget()
        // The picture last shown stays in memory. The album that plays may be the same with the next helper, and its picture
        // is then neither asked for nor told of again.
        playingKept = nil
        pictures.forgetKept()
        keeper.remove(Self.chosenFile)
        keeper.remove(Self.playingFile)
    }

    func forgetThePlaylists() {
        startAsking?.cancel()
        startAsking = nil
        keeper.remove(Self.playlistsFile)
    }

    /// Keeps the playlists that came, for the start page of the app's next start.
    func keepThePlaylists(_ reply: Reply, cameAt: Int) {
        guard let mark = pairing?.mark, let kept = KeptPlaylists(helper: mark, cameAt: cameAt, reply: reply) else { return }
        keeper.write(Data(kept.written.utf8), to: Self.playlistsFile)
    }

    /// These lines were chosen to play or to go next. The covers the songs among them name are kept, in memory
    /// and on the device, for when the songs play.
    func chose(_ lines: [Entry]) {
        guard chosen.chose(lines), let mark = pairing?.mark else { return }
        keeper.write(Data((mark + "\n" + chosen.written()).utf8), to: Self.chosenFile)
    }

    /// The helper's name for a line's cover. Where the helper gives none, the cover of the line of Apple Music
    /// that the track was chosen from on this remote, if it was.
    public func cover(of line: UpNextLine) -> String? { line.artwork ?? line.album.flatMap { chosen.of(line.title, by: line.artist, on: $0) } }

    /// Has the playing track's picture asked for when the track has changed. The old one is not shown for the new
    /// track.
    func picture() {
        // A track chosen from a line of Apple Music is asked about by that line's cover. Under its own name the
        // helper may give Music's picture, which for a track put next is another's.
        let of = state?.track.flatMap { track in
            (chosen.of(track.title, by: track.artist, on: track.album) ?? track.artwork)
                .map { PictureWatch.Of(ref: $0, title: track.title, artist: track.artist, album: track.album) }
        }
        switch pictures.track(of) {
        case .stays: break
        case .goes: artwork = nil
        case .returns: artwork = lastPicture
        }
    }

    /// Now Playing was laid out with a track, and with room for a picture this many pixels wide. A picture that
    /// has given way to a notice for a while is not asked for in a smaller size.
    public func pictureHasRoom(_ side: Int) { pictureRoom = max(pictureRoom, side) }

    /// What plays is shown alone, with room for a picture this many pixels wide. One that came for less room is
    /// asked for once more, since it would be blurred there for as long as its track plays. The next track's is
    /// asked for in this size from the start.
    public func pictureStandsAlone(_ side: Int) {
        pictureHasRoom(side)
        if artwork != nil, Wire.artworkSize(drawn: pictureRoom) > lastSize { pictures.larger() }
    }

    /// Asks the helper for a picture, as large as the screen draws it. `PictureWatch` says when to, and whether
    /// what comes is shown.
    func askForPicture(_ asking: PictureWatch.Asking) {
        let (of, size) = (asking.of, Wire.artworkSize(drawn: pictureRoom > 0 ? pictureRoom : surroundings.screen))
        session.request(.artwork(ref: of.ref, size: size)) { [weak self] outcome in
            guard let self else { return }
            guard case let .done(reply) = outcome, let sent = reply.artworkData else { return answered(asking, nil, size) }
            keeper.then { [weak self] in
                let picture = Data(base64Encoded: sent, options: .ignoreUnknownCharacters).flatMap(Picture.init)
                DispatchQueue.main.async { self?.answered(asking, picture, size) }
            }
        }
    }

    private func answered(_ asking: PictureWatch.Asking, _ picture: Picture?, _ size: Int) {
        let shows = pictures.answered(asking, mark: picture?.mark)
        // The same picture given again is known in this size too.
        if shows || picture != nil && picture == lastPicture { lastSize = size }
        if shows {
            artwork = picture
            lastPicture = picture
            tell()
        }
        keepThePicture(asking.of)
    }

    /// Keeps the playing track's picture on the device once it is settled: once for each track and picture.
    private func keepThePicture(_ of: PictureWatch.Of) {
        guard let mark = pictures.settled(of), let picture = lastPicture, picture.mark == mark, let helper = pairing?.mark else { return }
        let words = PictureWatch.words(of: of)
        guard playingKept?.isOf(helper: helper, ref: of.ref, words: words, mark: mark) != true else { return }
        let kept = KeptPicture(helper: helper, ref: of.ref, words: words, mark: mark, picture: picture.bytes)
        playingKept = kept
        keeper.write(kept.written(), to: Self.playingFile)
    }

    /// Asks the helper for the cover of a list's line, by the name the line gave. `CoverWatch` says when to, and what the outcome
    /// comes to.
    func askForCover(_ of: CoverWatch.Of, _ answered: @escaping (Data?, CoverWatch.Came) -> Void) {
        session.request(.artwork(ref: of.name, size: of.size)) { [weak self] outcome in
            guard case let .done(reply) = outcome, let sent = reply.artworkData, let self else {
                return answered(nil, CoverWatch.came(outcome, picture: false))
            }
            keeper.then {
                let data = Data(base64Encoded: sent, options: .ignoreUnknownCharacters)
                DispatchQueue.main.async { answered(data, CoverWatch.came(outcome, picture: data != nil)) }
            }
        }
    }
}
