// SPDX-License-Identifier: GPL-3.0-only
import RemoteModel
import SwiftUI

/// The cover of a list's line, by the name the helper gave it. Its place is plain until it comes. Where there is none to
/// come it has a note, as Now Playing has for a track with no picture, so that nobody waits for it.
struct CoverView: View {
    let name: String?
    var side = Measure.cover
    @EnvironmentObject private var controller: Controller
    @StateObject private var slot = Covers.Slot()
    @Environment(\.displayScale) private var scale

    var body: some View {
        ZStack {
            CoverPlace(side: side)
            if let image = slot.image {
                Image(decorative: image, scale: scale).resizable().scaledToFill()
            } else if name == nil || slot.isWithout {
                Image(systemName: "music.note").font(.system(size: side * 0.36)).foregroundColor(Look.dim.opacity(0.5))
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: side / 12, style: .continuous))
        .accessibilityHidden(true)
        .onAppear { show(name) }
        // What is written here is run as it was before the change, and still has the name from then. The new one is handed in.
        .onChange(of: name) { show($0) }
        .onDisappear { controller.covers.leave(slot) }
    }

    private func show(_ name: String?) {
        // A list's line has one size on every device, so that its covers are asked for once. A larger place asks for
        // what it draws.
        let drawn = Int(side * scale)
        controller.covers.show(name, size: side <= Measure.cover ? Wire.lineArtwork : Wire.artworkSize(drawn: drawn), in: slot)
    }
}

/// The plain square a cover comes into.
struct CoverPlace: View {
    var side = Measure.cover

    var body: some View { RoundedRectangle(cornerRadius: side / 12, style: .continuous).fill(Look.dim.opacity(0.18)).frame(width: side, height: side) }
}
