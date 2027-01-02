package org.idker.manager.bridge

/**
 * Typed boundary between the Android UI and a privileged helper.
 *
 * Implementations must map these operations to a provider-specific bridge.
 * Do not add arbitrary shell-command or raw partition-path parameters here.
 */
enum class RootProvider {
    NONE,
    MAGISK,
    KERNELSU,
    DIRECT_SU,
    UNKNOWN
}

enum class BootBackend {
    ANDROID_HOSTED,
    KEXEC,
    BOOTLOADER
}

enum class BootTarget {
    ANDROID,
    IDKER_LINUX
}

enum class CapabilityState {
    AVAILABLE,
    CANDIDATE,
    UNAVAILABLE,
    UNKNOWN,
    BLOCKED_BY_PROFILE
}

data class DeviceFingerprint(
    val manufacturer: String,
    val model: String,
    val codename: String,
    val board: String,
    val buildFingerprint: String
)

data class BridgeCapabilities(
    val protocolVersion: Int,
    val rootProvider: RootProvider,
    val privilegedAccess: CapabilityState,
    val kexec: CapabilityState,
    val bootloaderTargetSelection: CapabilityState,
    val verifiedReturnToAndroid: Boolean
)

data class BootArtifactSummary(
    val profileId: String?,
    val bootHeaderVersion: Int?,
    val ramdiskPartition: String?,
    val avbState: String?,
    val stockBackupVerified: Boolean,
    val diagnostic: String
)

sealed interface BridgeResult<out T> {
    data class Success<T>(val value: T) : BridgeResult<T>
    data class Failure(val code: String, val message: String) : BridgeResult<Nothing>
}

/**
 * Intentionally contains only fixed, typed operations.
 * Boot-changing methods must remain unimplemented until a profile has
 * a verified boot backend and a tested rollback route.
 */
interface PrivilegedBridge {
    suspend fun getCapabilities(): BridgeResult<BridgeCapabilities>
    suspend fun getDeviceFingerprint(): BridgeResult<DeviceFingerprint>
    suspend fun inspectBootArtifacts(): BridgeResult<BootArtifactSummary>
    suspend fun setNextBootTarget(target: BootTarget): BridgeResult<Unit>
    suspend fun cancelNextBootTarget(): BridgeResult<Unit>
    suspend fun restoreStockBoot(): BridgeResult<Unit>
}
