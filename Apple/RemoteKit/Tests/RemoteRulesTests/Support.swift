// SPDX-License-Identifier: GPL-3.0-only
@_exported import RemoteTestSupport
@testable import RemoteRules

/// A reference as the helper makes one.
func reference(_ fields: JSONObject) -> ItemReference { ItemReference(fields) }
