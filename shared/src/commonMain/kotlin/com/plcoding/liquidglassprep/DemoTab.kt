package com.plcoding.liquidglassprep

import androidx.compose.ui.graphics.Color

enum class DemoTab(
    val title: String,
    val accent: Color,
) {
    Home("Home", Color(0xFF3B82F6)),
    Search("Search", Color(0xFF10B981)),
    Profile("Profile", Color(0xFFF59E0B)),
}

data class DemoItem(
    val title: String,
    val subtitle: String,
)

fun DemoTab.sampleItems(): List<DemoItem> = List(30) { index ->
    DemoItem(
        title = "${title} entry ${index + 1}",
        subtitle = "Scroll to watch the glass bars react",
    )
}
