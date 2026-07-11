package com.plcoding.liquidglassprep

import androidx.compose.ui.window.ComposeUIViewController
import platform.UIKit.UIViewController

fun TabViewController(tabName: String): UIViewController = ComposeUIViewController {
    TabScreen(tab = DemoTab.valueOf(tabName))
}
