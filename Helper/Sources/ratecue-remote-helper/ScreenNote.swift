// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// A note on this Mac's screen, over the other windows, which stays until it is taken away or
/// somebody selects OK. It asks nothing, and stands in the way of nothing.
///
/// It is for a command that waits for the person at the Mac: they may not see where it prints, as
/// when an install is run over the network or by a program. Where there is no screen to show it on
/// there is no note, and the command has said the same in its own output.
final class ScreenNote {
    private let note: CFUserNotification?

    init(title: String, text: String) {
        var error: Int32 = 0
        let fields: [CFString: Any] = [
            kCFUserNotificationAlertHeaderKey: title, kCFUserNotificationAlertMessageKey: text, kCFUserNotificationDefaultButtonTitleKey: "OK"
        ]
        note = CFUserNotificationCreate(nil, 0, CFOptionFlags(kCFUserNotificationNoteAlertLevel), &error, fields as CFDictionary)
    }

    func close() {
        if let note { CFUserNotificationCancel(note) }
    }
}
