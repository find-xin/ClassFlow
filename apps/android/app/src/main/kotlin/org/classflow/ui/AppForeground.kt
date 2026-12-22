package org.classflow.ui

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

/** Process-level Activity foreground state used to pause UI clocks while backgrounded. */
object AppForeground {
    var isForeground by mutableStateOf(false)
        private set

    fun update(value: Boolean) {
        isForeground = value
    }
}
