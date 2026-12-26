package org.idker.manager.data

import android.content.Context
import android.os.Build
import android.os.Environment
import android.os.StatFs
import java.io.File

class DeviceProbe(context: Context) {
    private val profileRepository = ProfileRepository(context.applicationContext)

    fun collect(): DeviceSnapshot {
        val cpuInfo = readText("/proc/cpuinfo").orEmpty()
        val memInfo = readText("/proc/meminfo").orEmpty()
        val features = Regex("(?m)^Features\\s*:\\s*(.+)$")
            .find(cpuInfo)
            ?.groupValues
            ?.getOrNull(1)
            .orEmpty()
            .split(Regex("\\s+"))
            .filter { it.isNotBlank() }
            .toSet()

        val totalMemoryKiB = Regex("(?m)^MemTotal:\\s+(\\d+)\\s+kB")
            .find(memInfo)
            ?.groupValues
            ?.getOrNull(1)
            ?.toLongOrNull()

        val profile = profileRepository.matchProfile(Build.DEVICE)
        val nodes = listOf(
            "/dev/kgsl-3d0",
            "/dev/dri/card0",
            "/dev/fb0",
            "/dev/graphics/fb0",
            "/dev/input/event0",
            "/dev/snd"
        ).map { path -> HardwareNode(path, File(path).exists()) }

        val stat = runCatching { StatFs(Environment.getDataDirectory().absolutePath) }.getOrNull()
        val freeGiB = stat?.let { it.availableBytes.toDouble() / (1024.0 * 1024.0 * 1024.0) }

        val warnings = buildList {
            if (cpuInfo.isBlank()) add("无法读取 /proc/cpuinfo，CPU 特性检测不完整。")
            if (memInfo.isBlank()) add("无法读取 /proc/meminfo，内存检测不完整。")
            if (profile.first == null) add("没有匹配到设备 Profile；不会启用设备专用启动操作。")
            if (features.isNotEmpty() && "atomics" !in features) {
                add("CPU 未报告 ARM LSE（atomics）特性，需进一步确认 iDroid 兼容性。")
            }
            if ("paca" in features || "pacg" in features) {
                add("CPU 报告了 PAC 特性；4.19 内核需要相应 PAC key-control 回移植，否则应使用满足要求的更新内核。")
            }
            if (totalMemoryKiB != null && totalMemoryKiB < 6L * 1024L * 1024L) {
                add("设备内存低于 iDroid 当前文档列出的 6 GiB 最低基线。")
            }
            if (freeStorageGiB != null && freeStorageGiB < 50.0) {
                add("Android data 可用空间低于建议的 50 GiB；这不是独立 Linux guest 存储空间的验证。")
            }
            if (nodes.none { it.present && (it.path == "/dev/fb0" || it.path == "/dev/graphics/fb0" || it.path == "/dev/dri/card0") }) {
                add("未发现已知显示节点；这不等价于确认设备没有显示能力。")
            }
        }

        val suBinaryPresent = listOf(
            "/system/bin/su",
            "/system/xbin/su",
            "/sbin/su",
            "/debug_ramdisk/su"
        ).any { File(it).exists() }

        return DeviceSnapshot(
            manufacturer = Build.MANUFACTURER.orEmpty(),
            model = Build.MODEL.orEmpty(),
            deviceCodename = Build.DEVICE.orEmpty(),
            product = Build.PRODUCT.orEmpty(),
            board = Build.BOARD.orEmpty(),
            androidVersion = Build.VERSION.RELEASE.orEmpty(),
            sdkInt = Build.VERSION.SDK_INT,
            kernelRelease = System.getProperty("os.version").orEmpty(),
            supportedAbis = Build.SUPPORTED_ABIS.toList(),
            cpuFeatures = features,
            totalMemoryMiB = totalMemoryKiB?.div(1024),
            freeStorageGiB = freeGiB,
            hasLseAtomics = "atomics" in features,
            reportsPac = "paca" in features || "pacg" in features,
            hasSuBinary = suBinaryPresent,
            profileId = profile.first,
            profileStatus = profile.second,
            nodes = nodes,
            warnings = warnings
        )
    }

    private fun readText(path: String): String? = runCatching {
        File(path).takeIf { it.canRead() }?.readText()
    }.getOrNull()
}
