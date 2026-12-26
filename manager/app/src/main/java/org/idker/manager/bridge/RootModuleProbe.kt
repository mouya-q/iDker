package org.idker.manager.bridge

import java.io.File
import java.util.concurrent.TimeUnit

data class RootProbeReport(val fields: Map<String, String>) {
    fun value(key: String): String = fields[key].orEmpty()
    val partitions: Map<String, String>
        get() = fields.filter { it.key.startsWith("partition_") && it.value.isNotBlank() }
}

sealed interface RootProbeResult {
    data class Success(val report: RootProbeReport) : RootProbeResult
    data class Failure(val message: String) : RootProbeResult
}

/**
 * Explicit, read-only call to the optional Magisk/KernelSU module.
 *
 * The shell command is a fixed constant. No UI value is interpolated into
 * a su command, and the root helper accepts only the "probe" operation.
 */
class RootModuleProbe {
    fun run(): RootProbeResult {
        val helper = "/data/adb/modules/idker/bin/idker-rootctl"
        val command = "$helper probe"
        val process = try {
            ProcessBuilder("su", "-c", command)
                .redirectErrorStream(true)
                .start()
        } catch (error: Exception) {
            return RootProbeResult.Failure(
                error.message?.let { "无法启动 su：$it" } ?: "无法启动 su。"
            )
        }

        return try {
            if (!process.waitFor(12, TimeUnit.SECONDS)) {
                process.destroyForcibly()
                return RootProbeResult.Failure("Root 探测超时，已终止只读探测进程。")
            }

            val output = process.inputStream.bufferedReader().use { it.readText() }
            if (process.exitValue() != 0) {
                val detail = output.lineSequence().filter { it.isNotBlank() }.take(3).joinToString(" ")
                return RootProbeResult.Failure(
                    detail.ifBlank { "Root 探测失败。请确认已安装 iDker Root Integration 模块并授予 su 权限。" }
                )
            }

            val values = output.lineSequence()
                .mapNotNull { line ->
                    val split = line.indexOf('\t')
                    if (split <= 0) null else line.substring(0, split) to line.substring(split + 1)
                }
                .toMap()

            if (values["IDKER_ROOTCTL"] != "1") {
                RootProbeResult.Failure("Root helper 返回了未知协议数据。")
            } else {
                RootProbeResult.Success(RootProbeReport(values))
            }
        } catch (error: Exception) {
            process.destroyForcibly()
            RootProbeResult.Failure(error.message ?: "读取 Root 探测结果失败。")
        }
    }
}
