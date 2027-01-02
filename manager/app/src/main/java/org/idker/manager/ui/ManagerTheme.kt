package org.idker.manager.ui

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

private val IdkerColors = darkColorScheme(
    primary = Color(0xFFB8D9D0),
    onPrimary = Color(0xFF10201C),
    secondary = Color(0xFF9DB7C5),
    background = Color(0xFF101216),
    surface = Color(0xFF191D23),
    surfaceVariant = Color(0xFF252B33),
    onSurface = Color(0xFFE5E9EE),
    onSurfaceVariant = Color(0xFFA9B2BD),
    outline = Color(0xFF414A55)
)

@Composable
fun ManagerTheme(content: @Composable () -> Unit) {
    MaterialTheme(colorScheme = IdkerColors, content = content)
}
