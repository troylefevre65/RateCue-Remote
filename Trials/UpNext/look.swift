// SPDX-License-Identifier: GPL-3.0-only
//
// Can what plays next be read from Music's window?
//
//   swift Trials/UpNext/look.swift           look, and change nothing
//   swift Trials/UpNext/look.swift --open    have Music show its list when it does not, look, and put it back
//
// Music's scripting has no queue. Its window has one, which the View menu calls Playing Next, and Music
// gives it a name for Accessibility of its own: "play queue". This looks for it, and says how it is made.
//
// It plays nothing, chooses nothing in the list and brings nothing to the front. With --open it presses one
// item of the View menu, and presses it again at the end. The program it is run from needs macOS's access to
// Music's window. Without it nothing is read, and macOS is not asked for it.
//
// Every name is masked: a text that is not one of Music's own words for its window is printed as its length.
// Read what it prints all the same before it goes on a public page.

import AppKit
import ApplicationServices

setvbuf(stdout, nil, _IOLBF, 0)
let opens = CommandLine.arguments.contains("--open")
guard AXIsProcessTrusted() else {
    print("This program has no access to other programs' windows, so nothing was read.")
    exit(2)
}
guard let music = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Music").first, let place = music.bundleURL else {
    print("Music is not open.")
    exit(2)
}
let application = AXUIElementCreateApplication(music.processIdentifier)
AXUIElementSetMessagingTimeout(application, 3)

// MARK: Music's own words, from its own list, in the language it is shown in

let bundle = Bundle(url: place)
func word(_ key: String, _ english: String) -> String { bundle?.localizedString(forKey: key, value: english, table: "UserInterface") ?? english }
let container = word("AX_PLAYQUEUE_CONTAINER", "play queue")
let showItem = word("MENU_SHOW_PLAY_QUEUE", "Show Playing Next")
let hideItem = word("MENU_HIDE_PLAY_QUEUE", "Hide Playing Next")
let itsWords: Set<String> = {
    var words: Set<String> = [container, showItem, hideItem]
    if let path = bundle?.path(forResource: "UserInterface", ofType: "strings", inDirectory: nil, forLocalization: "en"),
       let table = NSDictionary(contentsOfFile: path) as? [String: String] {
        words.formUnion(table.values.filter { !$0.contains("%") })
    }
    return words
}()

/// A text as it may be shown: itself when it is one of Music's own words, and otherwise its length.
func masked(_ text: String) -> String {
    let plain = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if itsWords.contains(plain) { return "\"\(plain)\"" }
    if plain.hasPrefix("From ") { return "\"From \(masked(String(plain.dropFirst(5))))\"" }
    return "[\(plain.count) characters\(plain.contains(",") ? ", \(plain.split(separator: ",").count) parts" : "")]"
}

// MARK: Reading

var calls = 0
func value(_ element: AXUIElement, _ name: String) -> AnyObject? {
    calls += 1
    var value: AnyObject?
    return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
}
func text(_ element: AXUIElement, _ name: String) -> String { value(element, name) as? String ?? "" }
func children(_ element: AXUIElement) -> [AXUIElement] { value(element, kAXChildrenAttribute) as? [AXUIElement] ?? [] }
func names(_ element: AXUIElement) -> [String] {
    [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute].map { text(element, $0) }.filter { !$0.isEmpty }
}
func frame(_ element: AXUIElement) -> CGRect? {
    guard let raw = value(element, "AXFrame"), CFGetTypeID(raw) == AXValueGetTypeID() else { return nil }
    var rect = CGRect.zero
    return AXValueGetValue(raw as! AXValue, .cgRect, &rect) ? rect : nil
}
func now() -> Double { ProcessInfo.processInfo.systemUptime }
func milliseconds(_ since: Double) -> String { String(format: "%.0f ms", (now() - since) * 1000) }

/// One line for an element: its role, its names masked, and how many parts it has.
func line(_ element: AXUIElement) -> String {
    var line = text(element, kAXRoleAttribute)
    let subrole = text(element, kAXSubroleAttribute)
    if !subrole.isEmpty { line += "/" + subrole }
    let identifier = text(element, "AXIdentifier")
    if !identifier.isEmpty {
        line += " id=" + identifier.replacingOccurrences(of: "[0-9A-Fa-f]{5,}", with: "#", options: .regularExpression)
    }
    for (short, name) in [("title", kAXTitleAttribute), ("description", kAXDescriptionAttribute), ("value", kAXValueAttribute)] {
        let said = text(element, name)
        if !said.isEmpty { line += " \(short)=\(masked(said))" }
    }
    return line
}

/// The queue's container, and the way to it. The lists of tracks beside it can be long, and are not gone into.
func queue() -> (element: AXUIElement, way: [String], looked: Int)? {
    var looked = 0
    func walk(_ element: AXUIElement, _ way: [String]) -> (AXUIElement, [String])? {
        guard looked < 4_000, way.count < 30 else { return nil }
        looked += 1
        if names(element).contains(where: { $0.caseInsensitiveCompare(container) == .orderedSame }) { return (element, way) }
        let role = text(element, kAXRoleAttribute)
        if role == kAXMenuBarRole || role == kAXRowRole || role == kAXCellRole { return nil }
        for child in children(element).prefix(60) {
            if let found = walk(child, way + [text(child, kAXRoleAttribute)]) { return found }
        }
        return nil
    }
    for window in value(application, kAXWindowsAttribute) as? [AXUIElement] ?? [] {
        if let (element, way) = walk(window, [text(window, kAXRoleAttribute) + "/" + text(window, kAXSubroleAttribute)]) { return (element, way, looked) }
    }
    return nil
}

/// The item of the View menu that shows the list or puts it away.
func item(_ named: String) -> AXUIElement? {
    guard let raw = value(application, kAXMenuBarAttribute) else { return nil }
    for menu in children(raw as! AXUIElement) {
        for list in children(menu) {
            if let item = children(list).first(where: { text($0, kAXTitleAttribute) == named }) { return item }
        }
    }
    return nil
}

func isInFront() -> Bool { value(application, kAXFrontmostAttribute) as? Bool == true }

// MARK: The look

print("Music \(bundle?.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?") on macOS \(ProcessInfo.processInfo.operatingSystemVersionString)")
var windows: AnyObject?
let answer = AXUIElementCopyAttributeValue(application, kAXWindowsAttribute as CFString, &windows)
guard answer != .apiDisabled else {
    print("macOS gave the access and withholds Music's window. Its question may be waiting on the screen.")
    exit(2)
}
for window in windows as? [AXUIElement] ?? [] {
    print("a window: \(text(window, kAXSubroleAttribute)), minimized \(value(window, kAXMinimizedAttribute) as? Bool ?? false), "
        + "full screen \(value(window, "AXFullScreen") as? Bool ?? false)")
}
print("Music is in front: \(isInFront())")
for name in [showItem, hideItem] {
    if let item = item(name) { print("the menu has \"\(name)\", enabled \(value(item, kAXEnabledAttribute) as? Bool ?? false)") }
}

var began = now()
var found = queue()
print("the list is \(found == nil ? "not there" : "there") at first: \(milliseconds(began))")
var opened = false
if found == nil, opens {
    guard let item = item(showItem) else {
        print("The menu has no \"\(showItem)\", so the list was not opened.")
        exit(1)
    }
    began = now()
    print("pressed \"\(showItem)\": \(AXUIElementPerformAction(item, kAXPressAction as CFString) == .success)")
    opened = true
    while found == nil, now() - began < 5 {
        Thread.sleep(forTimeInterval: 0.1)
        found = queue()
    }
    print("the list came up: \(found != nil), after \(milliseconds(began)). Music is in front: \(isInFront())")
}
guard let found else {
    print(opens ? "The list was not found under the name \"\(container)\"." : "With --open it is opened, looked at and put away again.")
    exit(1)
}
print("the way to it: \(found.way.joined(separator: " > ")), \(found.looked) elements looked at")

// How it is made, to 160 lines, with no more than eight of a kind side by side.
var lines = 0
func show(_ element: AXUIElement, _ depth: Int) {
    guard lines < 160, depth < 14 else { return }
    lines += 1
    let parts = children(element)
    print(String(repeating: "  ", count: depth) + line(element) + (parts.isEmpty ? "" : " (\(parts.count))"))
    var inARow = 0
    var before = ""
    for part in parts {
        let kind = text(part, kAXRoleAttribute)
        inARow = kind == before ? inARow + 1 : 1
        before = kind
        if inARow == 9 { print(String(repeating: "  ", count: depth + 1) + "... and more of \(kind)") }
        if inARow > 8 { continue }
        show(part, depth + 1)
    }
}
show(found.element, 0)

// Every text in it, as the helper would read them: how many, and how long it takes.
calls = 0
began = now()
var texts = 0
var rows = 0
var inSight = 0
let room = frame(found.element) ?? .zero
func read(_ element: AXUIElement, _ depth: Int) {
    guard depth < 14, calls < 20_000 else { return }
    let role = text(element, kAXRoleAttribute)
    if role == kAXStaticTextRole { texts += 1 }
    if role == kAXRowRole || role == kAXCellRole {
        rows += 1
        if let place = frame(element), room.intersects(place) { inSight += 1 }
    }
    for part in children(element) { read(part, depth + 1) }
}
read(found.element, 0)
print("read whole: \(rows) rows or cells, \(inSight) of them in sight, \(texts) texts, \(calls) questions, \(milliseconds(began))")

if opened, let item = item(hideItem) {
    print("pressed \"\(hideItem)\": \(AXUIElementPerformAction(item, kAXPressAction as CFString) == .success)")
}
