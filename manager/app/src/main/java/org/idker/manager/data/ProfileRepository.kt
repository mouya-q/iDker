package org.idker.manager.data

import android.content.Context
import org.json.JSONObject

class ProfileRepository(private val context: Context) {
    fun matchProfile(deviceCodename: String): Pair<String?, String> {
        val files = context.assets.list("").orEmpty().filter { it.endsWith(".json") }
        for (file in files) {
            try {
                val json = context.assets.open(file).bufferedReader().use { it.readText() }
                val profile = JSONObject(json)
                val device = profile.optJSONObject("device") ?: continue
                if (device.optString("codename").equals(deviceCodename, ignoreCase = true)) {
                    return profile.optString("id").ifBlank { file.removeSuffix(".json") } to
                        profile.optJSONObject("validation")?.optString("level").orEmpty()
                }
            } catch (_: Exception) {
                // A malformed profile is ignored; the manager must not infer a match.
            }
        }
        return null to "unsupported"
    }
}
