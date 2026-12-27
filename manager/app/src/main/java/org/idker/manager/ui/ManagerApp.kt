package org.idker.manager.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Build
import androidx.compose.material.icons.outlined.Devices
import androidx.compose.material.icons.outlined.PhoneIphone
import androidx.compose.material.icons.outlined.Refresh
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.platform.LocalContext
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.idker.manager.data.DeviceProbe
import org.idker.manager.data.DeviceSnapshot
import org.idker.manager.bridge.RootModuleProbe
import org.idker.manager.bridge.RootProbeReport
import org.idker.manager.bridge.RootProbeResult

private data class ManagerTab(val title: String, val icon: ImageVector)

private val tabs = listOf(
    ManagerTab("设备", Icons.Outlined.Devices),
    ManagerTab("iOS", Icons.Outlined.PhoneIphone),
    ManagerTab("维护", Icons.Outlined.Build)
)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ManagerApp() {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var selectedTab by rememberSaveable { mutableIntStateOf(0) }
    var snapshot by remember { mutableStateOf<DeviceSnapshot?>(null) }
    var loading by remember { mutableStateOf(true) }
    var error by remember { mutableStateOf<String?>(null) }

    fun refresh() {
        loading = true
        error = null
        scope.launch {
            try {
                snapshot = withContext(Dispatchers.IO) {
                    DeviceProbe(context.applicationContext).collect()
                }
            } catch (failure: Exception) {
                error = failure.message ?: "设备探测失败"
            } finally {
                loading = false
            }
        }
    }

    LaunchedEffect(Unit) { refresh() }

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Column(verticalArrangement = Arrangement.spacedBy(1.dp)) {
                        Text("iDker", fontWeight = FontWeight.SemiBold)
                        Text(
                            "ANDROID / IOS BOOT MANAGER",
                            fontSize = 9.sp,
                            letterSpacing = 1.5.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
                },
                actions = {
                    Button(onClick = { refresh() }, enabled = !loading) {
                        Icon(Icons.Outlined.Refresh, contentDescription = null, modifier = Modifier.size(16.dp))
                        Text("刷新", modifier = Modifier.padding(start = 6.dp))
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(
                    containerColor = MaterialTheme.colorScheme.background
                )
            )
        },
        bottomBar = {
            NavigationBar(containerColor = MaterialTheme.colorScheme.surface) {
                tabs.forEachIndexed { index, tab ->
                    NavigationBarItem(
                        selected = selectedTab == index,
                        onClick = { selectedTab = index },
                        icon = { Icon(tab.icon, contentDescription = tab.title) },
                        label = { Text(tab.title) }
                    )
                }
            }
        },
        containerColor = MaterialTheme.colorScheme.background
    ) { insets ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(insets)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 18.dp, vertical = 12.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            when (selectedTab) {
                0 -> DevicePage(snapshot, loading, error)
                1 -> BootPage(snapshot)
                else -> MaintenancePage(snapshot, loading, error)
            }
        }
    }
}

@Composable
private fun DevicePage(data: DeviceSnapshot?, loading: Boolean, error: String?) {
    Eyebrow("DEVICE OVERVIEW")
    if (loading && data == null) {
        LoadingPanel()
        return
    }
    if (error != null && data == null) {
        InfoPanel("探测失败", error)
        return
    }
    val device = data ?: return

    Card(
        shape = RoundedCornerShape(26.dp),
        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface)
    ) {
        Column(Modifier.padding(20.dp), verticalArrangement = Arrangement.spacedBy(9.dp)) {
            Text(
                (device.manufacturer + " " + device.model).trim().ifBlank { "未知设备" },
                fontSize = 22.sp,
                fontWeight = FontWeight.SemiBold
            )
            Text(
                "CODENAME  " + device.deviceCodename.ifBlank { "unknown" },
                color = MaterialTheme.colorScheme.primary,
                fontSize = 11.sp,
                letterSpacing = 1.2.sp
            )
            HorizontalDivider(color = MaterialTheme.colorScheme.outline.copy(alpha = 0.35f))
            KeyValue("平台 / 板级", device.product + " · " + device.board)
            KeyValue("Android", device.androidVersion + " (API " + device.sdkInt + ")")
            KeyValue("Linux 内核", device.kernelRelease.ifBlank { "unknown" })
            KeyValue("ABI", device.supportedAbis.joinToString().ifBlank { "unknown" })
        }
    }

    Eyebrow("RUNTIME CAPABILITIES")
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        MetricCard(
            modifier = Modifier.weight(1f),
            title = "内存",
            value = device.totalMemoryMiB?.let { String.format("%.1f GB", it / 1024.0) } ?: "—",
            detail = "MemTotal"
        )
        MetricCard(
            modifier = Modifier.weight(1f),
            title = "可用空间",
            value = device.freeStorageGiB?.let { String.format("%.1f GB", it) } ?: "—",
            detail = "Android data"
        )
    }

    Card(
        shape = RoundedCornerShape(22.dp),
        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface)
    ) {
        Column(Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            CapabilityRow("ARM64", device.supportedAbis.any { it == "arm64-v8a" }, "64-bit ABI")
            CapabilityRow("LSE Atomics", device.hasLseAtomics, "CPU Features")
            CapabilityRow(
                "PAC 特性标记",
                device.reportsPac,
                if (device.reportsPac) "检测到 PAC 标记，需确认内核支持" else "CPU 未报告 PAC 标记"
            )
            CapabilityRow(
                "su 文件",
                device.hasSuBinary,
                if (device.hasSuBinary) "检测到 su 路径，不代表已获授权" else "未在常见路径发现"
            )
        }
    }

    Eyebrow("DEVICE NODES")
    Card(
        shape = RoundedCornerShape(22.dp),
        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface)
    ) {
        Column(Modifier.padding(horizontal = 18.dp, vertical = 7.dp)) {
            device.nodes.forEachIndexed { index, node ->
                Row(
                    modifier = Modifier.fillMaxWidth().padding(vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    StatusDot(node.present)
                    Text(
                        node.path,
                        modifier = Modifier.weight(1f).padding(start = 10.dp),
                        fontSize = 13.sp
                    )
                    Text(
                        if (node.present) "FOUND" else "—",
                        color = if (node.present) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
                        fontSize = 10.sp,
                        letterSpacing = 1.sp
                    )
                }
                if (index != device.nodes.lastIndex) {
                    HorizontalDivider(color = MaterialTheme.colorScheme.outline.copy(alpha = 0.22f))
                }
            }
        }
    }

    InfoPanel(
        "节点探测范围",
        "这里仅表示应用进程能否看到对应设备节点，不代表驱动已经完整工作，也不代表独立 Linux 环境中仍会存在同名节点。"
    )
    device.warnings.forEach { InfoPanel("需要注意", it) }
}

@Composable
private fun BootPage(device: DeviceSnapshot?) {
    Eyebrow("BOOT TARGET")
    Card(
        shape = RoundedCornerShape(26.dp),
        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface)
    ) {
        Column(Modifier.padding(20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                StatusDot(false)
                Text(
                    "独立 iOS 启动",
                    modifier = Modifier.padding(start = 9.dp),
                    fontSize = 18.sp,
                    fontWeight = FontWeight.SemiBold
                )
                Spacer(Modifier.weight(1f))
                Text("NOT READY", color = MaterialTheme.colorScheme.tertiary, fontSize = 10.sp)
            }
            Text(
                "尚未验证 Android → iDker Linux，以及 iDker → Android 的完整双向启动链。",
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 13.sp,
                lineHeight = 20.sp
            )
            HorizontalDivider(color = MaterialTheme.colorScheme.outline.copy(alpha = 0.35f))
            KeyValue("设备 Profile", device?.profileId ?: "未匹配")
            KeyValue("验证级别", device?.profileStatus ?: "unknown")
            KeyValue("Kexec 后端", "未验证")
            KeyValue("Bootloader 后端", "未验证")
            Button(onClick = {}, enabled = false, modifier = Modifier.fillMaxWidth()) {
                Text("重启进入 iOS")
            }
            Text(
                "当前版本不会修改 boot、init_boot、vendor_boot、vbmeta 或 userdata。启动控制将在回退路径验证后开放。",
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 11.sp,
                lineHeight = 17.sp
            )
        }
    }

    Eyebrow("RUNTIME MODES")
    InfoPanel(
        "Android-hosted",
        "Android 保持运行，由 Android 进程提供显示和硬件桥接。这与独立双启动不是同一种运行方式。"
    )
    InfoPanel(
        "Standalone Linux",
        "目标路径：Boot Controller → Linux Kernel + initramfs → iDroid ikernel → iOS 用户空间。需要逐机型适配内核、设备树和启动回退方案。"
    )
}

@Composable
private fun MaintenancePage(data: DeviceSnapshot?, loading: Boolean, error: String?) {
    val scope = rememberCoroutineScope()
    var rootProbeLoading by remember { mutableStateOf(false) }
    var rootProbeResult by remember { mutableStateOf<RootProbeResult?>(null) }

    Eyebrow("PROFILE & DIAGNOSTICS")
    if (loading && data == null) {
        LoadingPanel()
        return
    }
    if (error != null && data == null) {
        InfoPanel("探测失败", error)
        return
    }
    val device = data ?: return
    InfoPanel(
        "设备 Profile",
        device.profileId ?: "没有匹配 Profile。可以继续只读探测，但不会开放设备专用启动操作。"
    )
    ValueCard("验证级别", device.profileStatus)
    ValueCard("设备指纹", device.manufacturer + " / " + device.deviceCodename + " / " + device.board)
    ValueCard("CPU 特性", device.cpuFeatures.sorted().joinToString().ifBlank { "不可读取" })
    ValueCard("Android ABI", device.supportedAbis.joinToString().ifBlank { "unknown" })

    Eyebrow("PRIVILEGED ENVIRONMENT")
    InfoPanel(
        "按需 Root 探测",
        "需要先在 Magisk 或 KernelSU 中安装 iDker Root Integration 模块。点击后才会请求 su 权限；探测只读取启动槽位、AVB、kexec 状态和常见分区映射，不会写入分区。"
    )
    Button(
        onClick = {
            scope.launch {
                rootProbeLoading = true
                rootProbeResult = withContext(Dispatchers.IO) {
                    RootModuleProbe().run()
                }
                rootProbeLoading = false
            }
        },
        enabled = !rootProbeLoading,
        modifier = Modifier.fillMaxWidth()
    ) {
        Text(if (rootProbeLoading) "正在读取…" else "读取 Root 启动信息")
    }

    when (val result = rootProbeResult) {
        is RootProbeResult.Success -> {
            val report = result.report
            ValueCard("Root Provider", report.value("provider").ifBlank { "unknown" })
            ValueCard("Kernel", report.value("kernel_release"))
            ValueCard("Boot slot", report.value("boot_slot_suffix").ifBlank { "unknown" })
            ValueCard("Bootloader locked", report.value("bootloader_locked").ifBlank { "unknown" })
            ValueCard("Verified Boot", report.value("verified_boot_state").ifBlank { "unknown" })
            ValueCard("VBMeta state", report.value("vbmeta_device_state").ifBlank { "unknown" })
            ValueCard("KEXEC config", report.value("kexec_config").ifBlank { "unknown" })
            ValueCard("KEXEC_FILE config", report.value("kexec_file_config").ifBlank { "unknown" })
            ValueCard("kexec_load_disabled", report.value("kexec_load_disabled").ifBlank { "unknown" })
            ValueCard(
                "KEXEC 判断",
                when {
                    report.value("kexec_load_disabled") == "1" -> "当前内核禁止 kexec_load"
                    report.value("kexec_load_disabled") == "0" && report.value("kexec_config") == "yes" ->
                        "候选能力；尚未验证 DTB、设备停机和双向启动"
                    else -> "未知；需要匹配的内核配置和引导链验证"
                }
            )
            ValueCard("SECCOMP_FILTER", report.value("seccomp_filter").ifBlank { "unknown" })
            ValueCard("DEVTMPFS", report.value("devtmpfs").ifBlank { "unknown" })
            Eyebrow("BOOT PARTITIONS (READ-ONLY)")
            if (report.partitions.isEmpty()) {
                InfoPanel("未发现常见分区映射", "当前设备的 by-name 路径布局可能不同；这不能作为分区不存在的证据。")
            } else {
                report.partitions.forEach { (name, target) ->
                    ValueCard(name.removePrefix("partition_"), target)
                }
            }
            Eyebrow("ANDROID IMAGE HEADERS (READ-ONLY)")
            ValueCard("boot", imageHeaderSummary(report, "boot"))
            ValueCard("init_boot", imageHeaderSummary(report, "init_boot"))
            ValueCard("vendor_boot", imageHeaderSummary(report, "vendor_boot"))
            ValueCard(
                "vbmeta",
                report.value("vbmeta_image_status").ifBlank { "未探测" } +
                    " · " + report.value("vbmeta_image_magic").ifBlank { "magic unavailable" }
            )
            InfoPanel(
                "解析范围",
                "仅读取活动槽位镜像的格式标记、header version 和 page size。识别 AVB0 只表示发现 VBMeta magic，不代表签名、descriptor、链式信任或 AVB 状态已验证。"
            )
            InfoPanel(
                "能力边界",
                "存在 kexec_load_disabled 节点或分区映射都不能单独证明二阶段内核可启动。必须确认当前内核编译选项、boot image header、DTB/DTBO、AVB 和回退路径。"
            )
        }
        is RootProbeResult.Failure -> InfoPanel("Root 探测结果", result.message)
        null -> Unit
    }

    InfoPanel(
        "数据安全",
        "Root Integration 当前只有只读探测命令。尚未实现内核修补、boot 镜像写入、分区切换或重启操作。"
    )
}

private fun imageHeaderSummary(report: RootProbeReport, prefix: String): String {
    val status = report.value(prefix + "_image_status").ifBlank { "未探测" }
    val version = report.value(prefix + "_image_header_version")
    val pageSize = report.value(prefix + "_image_page_size")
    val details = mutableListOf(status)
    if (version.isNotBlank()) details += "header v" + version
    if (pageSize.isNotBlank()) details += pageSize + "-byte page"
    return details.joinToString(" · ")
}

@Composable
private fun Eyebrow(text: String) {
    Text(
        text,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        fontSize = 10.sp,
        letterSpacing = 1.7.sp,
        fontWeight = FontWeight.SemiBold
    )
}

@Composable
private fun KeyValue(label: String, value: String) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(label, color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 12.sp)
        Text(
            value,
            modifier = Modifier.padding(start = 12.dp),
            color = MaterialTheme.colorScheme.onSurface,
            fontSize = 12.sp,
            fontWeight = FontWeight.Medium,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis
        )
    }
}

@Composable
private fun ValueCard(label: String, value: String) {
    Card(
        shape = RoundedCornerShape(18.dp),
        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface)
    ) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(label, color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 11.sp)
            Text(value, fontWeight = FontWeight.Medium, fontSize = 14.sp)
        }
    }
}

@Composable
private fun MetricCard(modifier: Modifier, title: String, value: String, detail: String) {
    Card(
        modifier = modifier,
        shape = RoundedCornerShape(22.dp),
        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface)
    ) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(5.dp)) {
            Text(title, color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 11.sp)
            Text(value, fontSize = 22.sp, fontWeight = FontWeight.SemiBold)
            Text(detail, color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 10.sp)
        }
    }
}

@Composable
private fun CapabilityRow(title: String, available: Boolean, detail: String) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        StatusDot(available)
        Column(
            modifier = Modifier.weight(1f).padding(start = 10.dp),
            verticalArrangement = Arrangement.spacedBy(2.dp)
        ) {
            Text(title, fontWeight = FontWeight.Medium, fontSize = 13.sp)
            Text(detail, color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 10.sp)
        }
        Text(
            if (available) "YES" else "NO / UNKNOWN",
            color = if (available) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
            fontSize = 9.sp
        )
    }
}

@Composable
private fun StatusDot(active: Boolean) {
    val color = if (active) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.tertiary
    Spacer(Modifier.size(8.dp).background(color, CircleShape))
}

@Composable
private fun InfoPanel(title: String, body: String) {
    Card(
        shape = RoundedCornerShape(20.dp),
        colors = CardDefaults.cardColors(
            containerColor = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.65f)
        )
    ) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(title, fontWeight = FontWeight.SemiBold, fontSize = 13.sp)
            Text(
                body,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 12.sp,
                lineHeight = 18.sp
            )
        }
    }
}

@Composable
private fun LoadingPanel() {
    Card(
        modifier = Modifier.fillMaxWidth(),
        shape = RoundedCornerShape(22.dp),
        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface)
    ) {
        Row(
            modifier = Modifier.padding(20.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            CircularProgressIndicator(modifier = Modifier.size(22.dp), strokeWidth = 2.dp)
            Text("正在读取设备信息…", color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 13.sp)
        }
    }
}
