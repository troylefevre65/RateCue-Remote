// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import ApplicationServices
import RemoteCore

/// Where macOS gives the access to Music's window, and what to do there. macOS 27.3 puts no question
/// for it however a program asks: RateCue tried on Dec 23, 2026, with Music named and with none, in
/// front and behind, and macOS showed nothing and listed nothing. So the helper's setup opens the
/// pane, says the steps, and looks for the access to come.
public enum WindowAccess {
    /// The pane of System Settings, as an address it opens. On macOS 27.3 it is the one named System
    /// & App Protection Override: seen there on Dec 23, 2026. The pane's other address,
    /// `Privacy_AccessibilityApps`, is the Accessibility list, which does not hold the helper.
    public static let settingsURL = URL(
        string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility"
    )!

    /// What to do in the pane, for the Mac's own macOS.
    public static var steps: [String] { steps(for: ProcessInfo.processInfo.operatingSystemVersion) }

    public static func steps(for macOS: OperatingSystemVersion) -> [String] {
        if (macOS.majorVersion, macOS.minorVersion) >= (27, 3) {
            return [
                "In System & App Protection Override, remove RateCue Remote Helper if it is in the list: that entry is for an earlier build.",
                "Add RateCue Remote Helper. It is in the Applications folder of this account.",
                "Select Choose Apps, add Music, and click Done. macOS may ask for an administrator's name and password."
            ]
        }
        return ["In the list System Settings shows, turn RateCue Remote Helper on. Remove it and add it again if it is on already."]
    }
}

/// Music's window, through Accessibility. It is the one place where the helper goes around Music's
/// scripting, and it does so for one thing: Play Next, for which the scripting has no command.
///
/// It finds the one row Music has selected in a list of tracks, opens the menu that list has for
/// the row, and presses one item of it. Nothing else in the window is pressed and nothing is
/// typed. What it reads of the window is compared with the title looked for, and is neither kept
/// nor written to the log.
///
/// What it rests on was seen on the Hi-Fi Mac on Dec 22, 2026, with Music 1.7.3 on macOS 27.3:
///
/// - A link to a catalog track, handed to Music as the play sequence hands it, brings up the
///   album with that track's row selected, and does not touch what plays.
/// - The Song menu of the menu bar stays dimmed for such a row, with Music in front and with the
///   menu open. So the menu bar is no way in.
/// - The list of tracks offers Accessibility one action, to show its menu, and the menu is the one
///   for the selected row. It has Play Next. Pressed there with Music paused, it left Music paused
///   on its track, and the row's menu had one item more afterwards, Add to Queue.
/// - Music was in front each time. Whether the menu opens with Music behind was not tried.
/// - When the track that was paused had ended, the track put next played, and after it came a track
///   of another album than its own.
///
/// On macOS 27.3 the access this needs is given for one application at a time, under System & App
/// Protection Override, and the helper needs it for Music alone. With Music at Ask First there,
/// macOS reports the access as given and refuses each call until its question has been answered at
/// the Mac. RateCue met that on Dec 15, 2026, and its record has the rest.
struct MusicWindow {
    struct Settings {
        /// How long the track's row may take to come up, selected, after Music was told to show it.
        /// The app waits 13 seconds for its answer, and the four waits together are to fit in that.
        var rowWithin = 6.0
        /// How long the keyboard of the Mac is to have been quiet before Music is brought to the
        /// front, and how long that is waited for. With the four waits here it comes to 13 seconds,
        /// which is what the app waits for its answer.
        var quietFor = 1.0
        var quietWithin = 2.0
        /// How long Music may take to come to the front, and its menu to open.
        var frontWithin = 2.0
        var menuWithin = 2.0
        /// How long the menu may take to close by itself after the press.
        var closesWithin = 1.0
        var poll = 0.2
        /// The item, by its name in Music's menus. This is the English name: a Music in another
        /// language has another, and the helper then says that the menu has no such item.
        var item = "Play Next"
    }

    var settings = Settings()
    /// Given a line for the helper's log when the track's row did not come up. It has none of the
    /// words in Music's window.
    var log: (String) -> Void = { _ in }
    /// Seconds since a key was last pressed at this Mac, in any program. macOS gives it to every
    /// program, with no permission asked.
    var secondsSinceKey: () -> Double = {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown)
    }
    private let processIdentifier: pid_t
    private let application: AXUIElement

    init(processIdentifier: pid_t) {
        self.processIdentifier = processIdentifier
        application = AXUIElementCreateApplication(processIdentifier)
        // A Music that is slow to answer is not waited on for the six seconds that are the default.
        AXUIElementSetMessagingTimeout(application, 3)
    }

    /// True when macOS lets this program use Accessibility.
    static var isAllowed: Bool { AXIsProcessTrusted() }

    /// Asks macOS to offer the access to the person at the Mac. Before macOS 27.3 it shows an alert
    /// and puts the program in its list under Privacy & Security, Accessibility. On macOS 27.3 the
    /// same call showed nothing for RateCue, and the program is added by hand.
    static func askToBeAllowed() {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    /// Throws when macOS keeps this program from Music's window. It is asked before Music is told
    /// to show a track, so that a Mac that has not given the access has its window left as it was.
    func checkAccess() throws {
        guard Self.isAllowed else { throw MusicError.windowNotAllowed }
        // Given, and withheld: macOS answers so while its question about this program and Music waits.
        var windows: AnyObject?
        guard AXUIElementCopyAttributeValue(application, kAXWindowsAttribute as CFString, &windows) != .apiDisabled else {
            throw MusicError.windowWithheld
        }
    }

    /// Chooses Play Next for the row Music has selected, once that row is the track's. `found` is
    /// given the row as soon as there is one, whatever becomes of the choice after that. `activate`
    /// tells Music to come to the front, which is done through its scripting.
    func choosePlayNext(for wanted: Wanted, found foundRow: (Found) -> Void, activate: () throws -> Void) throws {
        try checkAccess()

        // The row. Music takes a moment to bring up what it was told to show.
        var selected = selections()
        var found = selected.first(where: wanted.isShown)
        let rowDeadline = Self.now() + settings.rowWithin
        while found == nil, Self.now() < rowDeadline {
            Thread.sleep(forTimeInterval: settings.poll)
            selected = selections()
            found = selected.first(where: wanted.isShown)
        }
        guard let found else {
            log("The track to play next did not come up in Music's window: \(wanted.track.account(of: selected.map(wanted.asRow))).")
            throw MusicError.window("The track did not come up in Music's window.")
        }
        foundRow(Found(selection: found, item: wanted.item, track: wanted.track))
        // A menu the person at the Mac has open is theirs, and is left alone.
        guard openMenu(near: found) == nil else { throw MusicError.window("A menu is open in Music's window, and was left alone.") }

        // Whatever is typed while Music is in front goes to Music. So Music is brought forward only
        // once the keyboard has been quiet for a moment, and not at all while somebody keeps typing.
        guard QuietKeyboard.wait(
            quietFor: settings.quietFor, within: settings.quietWithin, poll: 0.1, sinceKey: secondsSinceKey,
            now: Self.now, sleep: { Thread.sleep(forTimeInterval: $0) }
        ) else { throw MusicError.window(QuietKeyboard.refusal) }

        // Music to the front for the moment the menu is open, and whatever was in front back after.
        let wasInFront = applicationInFront()
        try activate()
        let frontDeadline = Self.now() + settings.frontWithin
        while !isInFront, Self.now() < frontDeadline { Thread.sleep(forTimeInterval: 0.05) }
        defer { bringBack(wasInFront) }
        guard isInFront else { throw MusicError.window("Music did not come to the front, so its menu was not opened.") }
        // The window may have changed while Music came forward.
        guard let row = selections().first(where: wanted.isShown), CFEqual(row.row, found.row) else {
            throw MusicError.window("The track did not stay selected in Music's window.")
        }

        // The menu. The call that opens it may not return while the menu is open, so it is given a second.
        AXUIElementSetMessagingTimeout(row.list, 1)
        _ = AXUIElementPerformAction(row.list, kAXShowMenuAction as CFString)
        AXUIElementSetMessagingTimeout(row.list, 3)
        var menu = openMenu(near: row)
        let menuDeadline = Self.now() + settings.menuWithin
        while menu == nil, Self.now() < menuDeadline {
            Thread.sleep(forTimeInterval: 0.1)
            menu = openMenu(near: row)
        }
        guard let menu else { throw MusicError.window("Music opened no menu for the track.") }
        guard let item = children(menu).first(where: { text($0, kAXTitleAttribute) == settings.item }),
              value(item, kAXEnabledAttribute) as? Bool == true else {
            close(menu, near: row)
            throw MusicError.window("Music's menu for the track has no \(settings.item) to choose.")
        }
        let pressed = AXUIElementPerformAction(item, kAXPressAction as CFString)
        // A menu closes by itself after a press. It is given the time to, since cancelling it sooner
        // could take the press back.
        let closeDeadline = Self.now() + settings.closesWithin
        while openMenu(near: row) != nil, Self.now() < closeDeadline { Thread.sleep(forTimeInterval: 0.1) }
        if openMenu(near: row) != nil { close(menu, near: row) }
        guard pressed == .success else { throw MusicError.window("Music did not take \(settings.item) from its menu.") }
    }

    // MARK: Reading the window

    /// The one row that is selected in a list, with what it holds in words.
    struct Selection {
        fileprivate let row: AXUIElement
        fileprivate let list: AXUIElement
        fileprivate let texts: [String]
    }

    /// A row that was found to be a track's, and the track it was found for.
    struct Found {
        fileprivate let selection: Selection
        fileprivate let item: NextItem
        fileprivate let track: TrackRow
    }

    /// The track whose row is looked for, with what the window had before Music was told to show it.
    struct Wanted {
        let item: NextItem
        let track: TrackRow
        /// What was selected then.
        let before: [Selection]
        /// The row that was found last, for whichever track.
        let last: Found?

        fileprivate func isShown(by selection: Selection) -> Bool { track.isShown(by: asRow(selection)) }

        /// The row as the track is compared with it.
        fileprivate func asRow(_ selection: Selection) -> SelectedRow {
            var found: FoundRow?
            if let last, CFEqual(last.selection.row, selection.row) {
                found = FoundRow(track: last.track, texts: last.selection.texts, isAskedForAgain: last.item.isTheSameTrack(as: item))
            }
            return SelectedRow(texts: selection.texts, before: before.first { CFEqual($0.row, selection.row) }?.texts, found: found)
        }
    }

    private static func now() -> Double { ProcessInfo.processInfo.systemUptime }

    private func value(_ element: AXUIElement, _ name: String) -> AnyObject? {
        var value: AnyObject?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    private func children(_ element: AXUIElement) -> [AXUIElement] { value(element, kAXChildrenAttribute) as? [AXUIElement] ?? [] }
    private func role(_ element: AXUIElement) -> String { value(element, kAXRoleAttribute) as? String ?? "" }
    private func text(_ element: AXUIElement, _ name: String) -> String { value(element, name) as? String ?? "" }

    /// The selected row of each list in Music's window that has exactly one. Only that row of a list
    /// is read, and not the list's other rows.
    func selections() -> [Selection] {
        var found: [Selection] = []
        var seen = 0
        func walk(_ element: AXUIElement, _ depth: Int) {
            guard seen < 4_000, depth < 30 else { return }
            seen += 1
            let kind = role(element)
            if kind == kAXTableRole || kind == kAXOutlineRole {
                let rows = value(element, kAXSelectedRowsAttribute) as? [AXUIElement] ?? []
                if rows.count == 1 { found.append(Selection(row: rows[0], list: element, texts: texts(of: rows[0]))) }
                return
            }
            for child in children(element) { walk(child, depth + 1) }
        }
        for window in value(application, kAXWindowsAttribute) as? [AXUIElement] ?? [] { walk(window, 0) }
        return found
    }

    /// What a row holds in words: the names in it, its times, and what its buttons are called.
    private func texts(of row: AXUIElement) -> [String] {
        var texts: [String] = []
        var seen = 0
        func walk(_ element: AXUIElement, _ depth: Int) {
            guard seen < 60, depth < 5 else { return }
            seen += 1
            for name in [kAXValueAttribute, kAXTitleAttribute, kAXDescriptionAttribute] {
                let said = text(element, name)
                if !said.isEmpty { texts.append(said) }
            }
            for child in children(element) { walk(child, depth + 1) }
        }
        walk(row, 0)
        return texts
    }

    /// The menu that is open for the row, if one is. A menu that a list opens is held by the list,
    /// or is where the keyboard is, and otherwise is looked for anywhere but in the menu bar.
    private func openMenu(near row: Selection) -> AXUIElement? {
        func isMenu(_ element: AXUIElement) -> Bool { role(element) == kAXMenuRole }
        for holder in [row.list, row.row] {
            if let menu = children(holder).first(where: isMenu) { return menu }
        }
        if let focused = value(application, kAXFocusedUIElementAttribute) {
            var element = focused as! AXUIElement
            for _ in 0..<6 {
                if isMenu(element) { return element }
                guard let parent = value(element, kAXParentAttribute) else { break }
                element = parent as! AXUIElement
            }
        }
        var found: AXUIElement?
        func walk(_ element: AXUIElement, _ depth: Int) {
            guard found == nil, depth < 6 else { return }
            let kind = role(element)
            if kind == kAXMenuBarRole { return }
            if kind == kAXMenuRole {
                found = element
                return
            }
            // A list's rows hold no menu of their own, and a long list is not walked for one.
            if kind == kAXTableRole || kind == kAXOutlineRole { return }
            for child in children(element) { walk(child, depth + 1) }
        }
        walk(application, 0)
        return found
    }

    /// Closes a menu this program opened: by cancelling it, and with the Escape key, sent to Music
    /// alone, when it is open still.
    private func close(_ menu: AXUIElement, near row: Selection) {
        _ = AXUIElementPerformAction(menu, kAXCancelAction as CFString)
        Thread.sleep(forTimeInterval: 0.3)
        guard openMenu(near: row) != nil else { return }
        for down in [true, false] {
            CGEvent(keyboardEventSource: nil, virtualKey: 53, keyDown: down)?.postToPid(processIdentifier)
            Thread.sleep(forTimeInterval: 0.05)
        }
        Thread.sleep(forTimeInterval: 0.3)
    }

    // MARK: Which application is in front

    private var isInFront: Bool { value(application, kAXFrontmostAttribute) as? Bool == true }

    /// The application that is in front, when it is not Music. It is asked before Music is brought
    /// forward, so what AppKit knows is current: the main thread's loop, which keeps it so, has run
    /// since the last request. Accessibility is asked first all the same, since it answers afresh,
    /// and is not counted on: an access given for Music alone may not cover the question.
    private func applicationInFront() -> URL? {
        var pid: pid_t = 0
        if let focused = value(AXUIElementCreateSystemWide(), kAXFocusedApplicationAttribute),
           AXUIElementGetPid(focused as! AXUIElement, &pid) == .success, pid != 0 {
            return pid == processIdentifier ? nil : NSRunningApplication(processIdentifier: pid)?.bundleURL
        }
        guard let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier != processIdentifier else { return nil }
        return front.bundleURL
    }

    private func bringBack(_ application: URL?) {
        guard let application else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: application, configuration: configuration)
    }
}
