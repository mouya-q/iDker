package org.idker.manager.bridge

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * Magisk/KernelSU adapter for the fixed read-only module helper.
 *
 * Boot-changing operations deliberately return NOT_READY until a device
 * profile has a verified forward and reverse boot path.
 */
class SuPrivilegedBridge : PrivilegedBridge {
    private suspend fun probe(): BridgeResult<RootProbeReport> =
        when (val result = withContext(Dispatchers.IO) { RootModuleProbe().run() }) {
            is RootProbeResult.Success -> BridgeResult.Success(result.report)
            is RootProbeResult.Failure -> BridgeResult.Failure("ROOT_PROBE_FAILED", result.message)
        }

    override suspend fun getCapabilities(): BridgeResult<BridgeCapabilities> {
        val report = when (val result = probe()) {
            is BridgeResult.Success -> result.value
            is BridgeResult.Failure -> return result
        }

        val provider = when (report.value("provider").lowercase()) {
            "magisk" -> RootProvider.MAGISK
            "kernelsu" -> RootProvider.KERNELSU
            else -> RootProvider.UNKNOWN
        }
        val kexecState = when {
            report.value("kexec_load_disabled") == "1" -> CapabilityState.UNAVAILABLE
            report.value("kexec_load_disabled") == "0" && report.value("kexec_config") == "yes" ->
                CapabilityState.CANDIDATE
            else -> CapabilityState.UNKNOWN
        }

        return BridgeResult.Success(
            BridgeCapabilities(
                protocolVersion = 1,
                rootProvider = provider,
                privilegedAccess = CapabilityState.AVAILABLE,
                kexec = kexecState,
                bootloaderTargetSelection = CapabilityState.UNKNOWN,
                verifiedReturnToAndroid = false
            )
        )
    }

    override suspend fun getDeviceFingerprint(): BridgeResult<DeviceFingerprint> {
        val report = when (val result = probe()) {
            is BridgeResult.Success -> result.value
            is BridgeResult.Failure -> return result
        }
        return BridgeResult.Success(
            DeviceFingerprint(
                manufacturer = report.value("manufacturer"),
                model = report.value("model"),
                codename = report.value("device"),
                board = report.value("board"),
                buildFingerprint = report.value("build_fingerprint")
            )
        )
    }

    override suspend fun inspectBootArtifacts(): BridgeResult<BootArtifactSummary> {
        val report = when (val result = probe()) {
            is BridgeResult.Success -> result.value
            is BridgeResult.Failure -> return result
        }
        val knownPartitions = report.partitions.keys
            .map { it.removePrefix("partition_") }
            .sorted()
            .joinToString()
            .ifBlank { "none detected" }

        return BridgeResult.Success(
            BootArtifactSummary(
                profileId = null,
                bootHeaderVersion = null,
                ramdiskPartition = null,
                avbState = report.value("verified_boot_state").takeIf { it.isNotBlank() },
                stockBackupVerified = false,
                diagnostic = "Read-only partition links observed: $knownPartitions. Boot header, image contents, AVB chain and stock backup have not been inspected."
            )
        )
    }

    override suspend fun setNextBootTarget(target: BootTarget): BridgeResult<Unit> =
        BridgeResult.Failure(
            "NOT_READY",
            "Boot target ${target.name} is disabled until this device has a verified boot backend and return-to-Android path."
        )

    override suspend fun cancelNextBootTarget(): BridgeResult<Unit> =
        BridgeResult.Failure("NOT_IMPLEMENTED", "No pending boot-target state is managed by this build.")

    override suspend fun restoreStockBoot(): BridgeResult<Unit> =
        BridgeResult.Failure("NOT_IMPLEMENTED", "No boot image has been modified or backed up by this build.")
}
