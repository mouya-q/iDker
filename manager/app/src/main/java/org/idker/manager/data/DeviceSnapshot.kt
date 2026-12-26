package org.idker.manager.data

data class HardwareNode(
    val path: String,
    val present: Boolean
)

data class DeviceSnapshot(
    val manufacturer: String,
    val model: String,
    val deviceCodename: String,
    val product: String,
    val board: String,
    val androidVersion: String,
    val sdkInt: Int,
    val kernelRelease: String,
    val supportedAbis: List<String>,
    val cpuFeatures: Set<String>,
    val totalMemoryMiB: Long?,
    val freeStorageGiB: Double?,
    val hasLseAtomics: Boolean,
    val reportsPac: Boolean,
    val hasSuBinary: Boolean,
    val profileId: String?,
    val profileStatus: String,
    val nodes: List<HardwareNode>,
    val warnings: List<String>
)
