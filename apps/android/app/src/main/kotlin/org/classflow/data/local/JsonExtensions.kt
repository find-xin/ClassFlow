package org.classflow.data.local

import org.json.JSONObject

/**
 * Android's org.json `optString` stringifies JSONObject.NULL as "null"; these helpers keep
 * explicit null/missing fields null instead of leaking literal "null" into models, exports or sync.
 */
internal fun JSONObject.optNullableString(key: String): String? {
    if (!has(key) || isNull(key)) return null
    val value = opt(key)
    return if (value == null || value == JSONObject.NULL) null else value.toString()
}

internal fun JSONObject.optStringOr(key: String, fallback: String): String =
    optNullableString(key)?.takeIf { it.isNotEmpty() } ?: fallback

internal fun JSONObject.optNonEmptyString(key: String): String? =
    optNullableString(key)?.takeIf { it.isNotEmpty() }
