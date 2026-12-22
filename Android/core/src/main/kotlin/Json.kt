// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlin.math.abs
import kotlin.math.floor

// How a field of a message is read. A field of the wrong kind reads as absent, so that a message
// from a later helper is read as far as this build understands it and no further.

internal val JsonElement?.asText: String?
    get() = (this as? JsonPrimitive)?.takeIf { it.isString }?.content

internal val JsonElement?.asFlag: Boolean?
    get() = (this as? JsonPrimitive)?.takeIf { !it.isString }?.booleanOrNull

/** A number from JSON. A string and a Boolean are not one. */
internal val JsonElement?.asNumber: Double?
    get() = (this as? JsonPrimitive)?.takeIf { !it.isString }?.doubleOrNull?.takeIf { it.isFinite() }

/** A whole number from JSON. A fraction is not one. */
internal val JsonElement?.asWhole: Int?
    get() = asNumber?.takeIf { it == floor(it) && abs(it) <= Int.MAX_VALUE }?.toInt()

internal fun JsonObject.text(key: String): String? = this[key].asText

internal fun JsonObject.flag(key: String): Boolean? = this[key].asFlag

internal fun JsonObject.number(key: String): Double? = this[key].asNumber

internal fun JsonObject.whole(key: String): Int? = this[key].asWhole

internal fun JsonObject.part(key: String): JsonObject? = this[key] as? JsonObject

internal fun JsonObject.list(key: String): JsonArray? = this[key] as? JsonArray
