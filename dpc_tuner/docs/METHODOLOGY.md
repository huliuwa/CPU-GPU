# fps-dpc-tuner 完整诊断与调优方法论（SOP）

> [!NOTE]
> **2026-12-26 合并更新说明**：本文件已并入 [`huliuwa/CPU-GPU`](../../README.md)。在后续《三角洲行动》DX12 实测中，此前《无畏契约》DX11 验证过的 `RTX 3080 → CPU 10` 单核死绑出现了 `82.90 cycletime` / `4.22 ms dxgkrnl` 拥堵；解除死绑恢复 OS 默认后，2h46m 平均中断延迟 **`8.06 µs`**（`99.9968% < 250 µs`），双游戏零报错。因此**默认推荐先保留 `GPU` 与 `USB xHCI` 均为系统默认分发**，仅在实测证明某核心长期单核拥堵时再做拆核对照。

本文档总结了一套**可复用到任意 Windows 11 FPS 主机**的“测量驱动”低延迟诊断流程，避免无意义的玄学调参。

---

## 阶段 0：备份与只读体检

1. 手动创建一个 **Windows 系统还原点**。
2. 管理员 PowerShell 运行 `scripts/02_backup.ps1`（导出注册表、电源计划、`bcdedit`、网卡属性、PCI 中断快照并生成 `rollback.ps1`）。
3. 运行 `scripts/01_audit.ps1`，重点核对：
   * USB 键鼠是否经过了板载/外置 `Generic USB Hub`（应直连 PCH/CPU Root Hub）；
   * `bcdedit` 是否误加了 `useplatformclock` / `disabledynamictick`；
   * `VBS/HVCI`、`Secure Boot`、`TPM 2.0` 是否满足所玩游戏反作弊要求；
   * 显卡、USB xHCI、网卡是否已开启 `MSI=1`；
   * 是否存在开启“允许关闭以节能”的 USB 设备；
   * 是否有 RGB 轮询软件（如 Armoury Crate / AURA / iCUE / L-Connect）或多余虚拟音频驱动常驻。

---

## 阶段 1：双基线采集（必须区分“桌面”和“游戏”）

用 **LatencyMon** 做两组互不污染的采集：

1. **纯桌面基线（3–5 分钟）**  
   * 重启后不开游戏、不开启动器、不开浏览器/监控悬浮窗。  
   * 点击开始后不要拖动 LatencyMon 窗口（其老旧 Win32/GDI UI 在高刷/高回报率鼠标下拖动本身会卡顿）。
2. **游戏内基线（5–15 分钟）**  
   * **先进训练场或对局站稳后再点开始**，期间 **不要 Alt+Tab 切屏**（切屏会产生虚假的 `dxgkrnl`/`nvlddmkm` 7–8ms 尖峰）。  
   * 同时可配合 `CapFrameX` / `PresentMon` 记录：`Avg FPS`、`1% Low`、`0.1% Low`、`Display Mode`（需为 `Hardware: Independent Flip`）与 GPU 占用率。

### 如何读报告（别被假象吓到）

* **先看 `CPUs` 页**：把每个核的 `Interrupt cycle time` 除以测试分钟数（`s/min`），找出长期吞掉 50%+ 中断的“重灾核”以及几乎为 `0` 的“空闲核”。
* **再看 `Drivers` 页**：
  * `dxgkrnl.sys` / `nvlddmkm.sys` 高 → 图形调度 / 覆盖层 / 驱动版本 / 与 USB 争核；
  * `Wdf01000.sys` 高 → KMDF 大筐（常见为 `USBXHCI` 键鼠耳机/内部 USB 声卡、或被显卡中断拖累等待）；
  * `storport.sys` 高 + 硬缺页暴涨 → 先看 `Hard pagefaults` 最高进程是不是反作弊扫盘（如 `sguard64.exe`）或游戏启动加载资源，不要盲怪 SSD；
  * `Interrupt to user process latency` 单次飙红 → 检查 `Processes` 页是不是后台工具刚好发生了硬缺页。
* **纯桌面干净（`< 0.2ms`）但游戏里飙高** → 优先查核心中断拥堵、`nvlddmkm` 负载、覆盖层、限帧（压 GPU 占用至 85–90%）。
* **纯桌面就已飙高** → 查驱动版本、后台轮询服务、电源管理 / BIOS C-states & ASPM、或用 Windows 自带 `wpr` 抓包精准定位子驱动。

---

## 阶段 2：先清明确噪声，再动内核策略（单变量！）

按风险从低到高，**每次只改一层并记录**：

1. **物理与外设减负**：键鼠直连原生口、无线接收器用延长线拉近至 15–20cm、板载 RGB/风扇轮询全家桶彻底卸载（风扇交回 BIOS Q-Fan）、禁用不用的虚拟音频驱动与多余覆盖层（ShadowPlay / Discord / Xbox Game Bar）。
2. **USB 省电关闭（含底层 HID 注册表！）**：用 `scripts/03_cleanup_common.ps1` 同时关闭 WMI `MSPower_DeviceEnable=True` 以及指定外设 `Device Parameters` 下的 `EnhancedPowerManagementEnabled` 与 `AllowIdleIrpInD3`（**换回无线接收器模式时务必重跑一次，因为新 PID 会重新默认开省电！**）。
3. **硬件中断拆核（`scripts/04_irq_split.ps1`）**：
   * **核心原则**：优先把**独立显卡**隔离到空闲物理核心；**接有 4K/8KHz 高回报率键鼠时，切忌盲目把 `USB xHCI` 单核死绑到 P-Core**（全主板后置 USB 口汇聚同一颗 `xHCI`，一旦该核被游戏线程占满，键鼠会同时阻塞滞后；此时优先保持 `USB xHCI` 为系统默认，仅隔离独显即可）。
   * **Intel 12/13/14 代混合架构实测案例（i5-13600KF 6P+8E + 1K 鼠标 + 8K 磁轴键盘）**：
     * 逻辑核 `0/1, 2/3, 4/5, 6/7, 8/9, 10/11` 为 6 颗 P-Core；`12–19` 为 8 颗 E-Core。
     * 最终验证最稳方案：**仅将 `RTX 3080 → CPU 10`，`USB xHCI` 保持默认**。
     * `Priority` 留空（`Undefined`），避免高优先级互相饿死。
     * 多队列网卡（如 I225-V `MessageNumberLimit=5`）若本身在 LatencyMon 中干净，**保持默认即可**。
   * **额外排查项**：检查 Windows 系统事件日志中是否有反复加载失败的孤儿虚拟 HID 驱动（如 `Kernel-PnP 219` 报错的电脑协同虚拟键鼠驱动），确认非手机 ADB/Fastboot 后再清除。
   * **AMD Ryzen 示例**：优先把 GPU 和 USB 错开到不承载主渲染线程的空闲物理核（双 CCD 机型需测试同 CCD vs 跨 CCD，以 `1% Low` 为准）。
   * **注意**：必须重启后才生效，且每次写入前可用 `-WhatIfOnly` 预览。

---

## 阶段 3：复测与决定是否继续“榨最后 5%”

1. **重启后按完全相同方法复测**，将各项耗时 **按分钟归一化（`s/min`）** 对比。
2. **何时停手**：游戏主核群全部绿色（`< 0.15ms`）、USB 与 GPU 完全解耦、实战体感与 `1% Low` 明显改善时即可收工——**过度调优反而更容易引入新不稳定**。
3. **仍有瓶颈才考虑进阶项**：
   * `wpr` / Windows Performance Analyzer 精准拆解 `Wdf01000.sys` 子驱动；
   * 显卡驱动 DDU + NVCleanstall（仅装 `Display Driver` + `PhysX`）对比；
   * `GlobalTimerResolutionRequests=1` + `SetTimerResolution` 配合 `MeasureSleep` 实测（每台机最佳值不同，不要盲填 `0.507`）；
   * `Win32PrioritySeparation` 在 `22` / `24` / `40` 间盲测（修改即生效，无需重启）。
