package com.geekyants.device_shield.detection

import android.os.Looper
import java.io.File

/**
 * Looks for instrumentation frameworks inside this process: Frida (server
 * attach or gadget), Xposed / LSPosed / EdXposed, and Substrate or Riru.
 *
 * String matching only. A renamed Frida build or a hidden LSPosed defeats
 * it, and the check itself can be hooked; it raises the cost of an attack,
 * nothing more.
 */
object HookDetector {
    // Upper bound on lines read from each /proc file. A large app's maps has
    // a few thousand entries; this stops a pathological one from stalling.
    private const val MAX_LINES = 50_000

    private val fridaLibraries = listOf("frida-agent", "frida-gadget", "libfrida", "gum-js")
    private val hookLibraries = listOf("xposedbridge.jar", "liblspd", "libsubstrate", "libriru")
    private val xposedStackMarkers = listOf("de.robv.android.xposed", "org.lsposed", "lsphooker")

    // Frida's own thread names (comm is cut to 15 characters). gmain and
    // gdbus are GLib's, which other libraries also start, so they can't
    // decide on their own.
    private val fridaThreads = setOf("frida-gadget", "gum-js-loop", "pool-frida")
    private val glibThreads = setOf("gmain", "gdbus")

    fun check(): Map<String, Any> = evaluate(
        mappedFiles = readLines(File("/proc/self/maps")),
        threadNames = readThreadNames(),
        xposedBridgeLoadable = isClassLoadable("de.robv.android.xposed.XposedBridge"),
        // The main thread's stack, because this runs on a background thread:
        // Xposed's entry point sits at the bottom of the main thread only.
        stackTrace = Looper.getMainLooper().thread.stackTrace.map { it.className }
    )

    internal fun evaluate(
        mappedFiles: List<String>,
        threadNames: List<String>,
        xposedBridgeLoadable: Boolean,
        stackTrace: List<String>
    ): Map<String, Any> {
        val maps = mappedFiles.map { it.lowercase() }
        val threads = threadNames.map { it.trim().lowercase() }
        val stack = stackTrace.map { it.lowercase() }

        val signals = buildList {
            if (maps.any { line -> fridaLibraries.any { line.contains(it) } }) add("frida_in_memory")
            if (threads.any { it in fridaThreads }) add("frida_threads")
            if (threads.any { it in glibThreads }) add("glib_threads")
            if (xposedBridgeLoadable || stack.any { line -> xposedStackMarkers.any { line.contains(it) } }) {
                add("xposed_in_process")
            }
            if (maps.any { line -> hookLibraries.any { line.contains(it) } }) add("hook_library_in_memory")
        }
        return mapOf("signals" to signals)
    }

    private fun readLines(file: File): List<String> = try {
        file.useLines { it.take(MAX_LINES).toList() }
    } catch (ignored: java.io.IOException) {
        emptyList()
    }

    private fun readThreadNames(): List<String> =
        File("/proc/self/task").listFiles().orEmpty().take(MAX_LINES).mapNotNull { task ->
            readLines(File(task, "comm")).firstOrNull()
        }

    private fun isClassLoadable(name: String): Boolean = try {
        Class.forName(name, false, ClassLoader.getSystemClassLoader())
        true
    } catch (ignored: ClassNotFoundException) {
        false
    }
}
