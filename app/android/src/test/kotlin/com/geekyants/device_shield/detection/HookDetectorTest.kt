package com.geekyants.device_shield.detection

import kotlin.test.Test
import kotlin.test.assertEquals

internal class HookDetectorTest {
    private val cleanMaps = listOf(
        "7f1a000000-7f1a100000 r-xp 00000000 fd:00 123 /system/lib64/libc.so",
        "7f1b000000-7f1b200000 r-xp 00000000 fd:00 456 /data/app/~~x/base.apk"
    )
    private val cleanThreads = listOf("main", "RenderThread", "1.ui", "device_shield-checks")
    private val cleanStack =
        listOf("android.os.Looper", "android.app.ActivityThread", "com.android.internal.os.ZygoteInit")

    private fun signals(
        maps: List<String> = cleanMaps,
        threads: List<String> = cleanThreads,
        xposedBridgeLoadable: Boolean = false,
        stack: List<String> = cleanStack
    ): Any? = HookDetector.evaluate(maps, threads, xposedBridgeLoadable, stack)["signals"]

    @Test
    fun evaluate_shouldReportNothing_whenTheProcessIsClean() {
        assertEquals(emptyList<String>(), signals())
    }

    @Test
    fun evaluate_shouldReportFrida_whenTheGadgetIsMapped() {
        val maps =
            cleanMaps + "7f1c000000-7f1d000000 r-xp 00000000 fd:00 789 /data/app/~~x/lib/arm64/libfrida-gadget.so"

        assertEquals(listOf("frida_in_memory"), signals(maps = maps))
    }

    @Test
    fun evaluate_shouldReportFrida_whenTheServerAgentIsMapped() {
        val maps = cleanMaps + "7f1c000000-7f1d000000 r-xp 00000000 00:00 0 /memfd:frida-agent-64.so (deleted)"

        assertEquals(listOf("frida_in_memory"), signals(maps = maps))
    }

    @Test
    fun evaluate_shouldReportFridaThreads_whenFridasOwnThreadsRun() {
        assertEquals(listOf("frida_threads"), signals(threads = cleanThreads + "gum-js-loop\n"))
        assertEquals(listOf("frida_threads"), signals(threads = cleanThreads + "pool-frida"))
        assertEquals(listOf("frida_threads"), signals(threads = cleanThreads + "frida-gadget"))
    }

    @Test
    fun evaluate_shouldReportOnlyAWeakSignal_whenAnAppRunsItsOwnGLib() {
        assertEquals(listOf("glib_threads"), signals(threads = cleanThreads + "gmain" + "gdbus"))
    }

    @Test
    fun evaluate_shouldReportXposed_whenXposedBridgeIsLoadable() {
        assertEquals(listOf("xposed_in_process"), signals(xposedBridgeLoadable = true))
    }

    @Test
    fun evaluate_shouldReportXposed_whenTheMainThreadStackShowsIt() {
        val stack = cleanStack + "de.robv.android.xposed.XposedBridge"

        assertEquals(listOf("xposed_in_process"), signals(stack = stack))
    }

    @Test
    fun evaluate_shouldReportAHookLibrary_whenLsposedIsMapped() {
        val maps = cleanMaps + "7f1c000000-7f1d000000 r-xp 00000000 fd:00 1 /data/adb/lspd/bin/liblspd.so"

        assertEquals(listOf("hook_library_in_memory"), signals(maps = maps))
    }
}
