# fps-dpc-tuner

**Measurement-driven, single-variable, fully reversible** Windows 11 FPS latency & DPC/ISR tuning toolkit.

> 不做“万条一键神秘优化包”，不盲抄网络注册表键值。  
> **核心理念：先备份与只读体检 → 跑 `LatencyMon` 定位真正堵车的核心与驱动 → 只动有数据依据的最小项 → 每次改动自动生成回滚脚本 → 复测对比验收。**

---

## 实测案例（i5-13600KF + Z690-A D4 + RTX 3080 + 1080p 400Hz + Win11 26H2）

在《三角洲行动》实战 + 桌面对照中，未绑核前 Windows 默认把全系统 **65% 的 ISR 与 59% 的 DPC** 全堆在了 **`CPU 2`** 上（57 分钟累计 **`126.25s`** DPC 耗时），`USB xHCI`（`Wdf01000.sys`）与 `dxgkrnl` / `nvlddmkm` 在 `CPU 1 / 2 / 6` 正面互殴。

执行 **低风险精准清理 + `IntPolicy` 中断物理拆核**后的对比数据：

| 指标 | 拆核前+切屏 (`8:37`) | 拆核前 实战 (`56:56`) | **拆核后 训练场 (`5:04`)** |
| --- | --- | --- | --- |
| **`dxgkrnl.sys` 最高 DPC** | `8.114 ms` | `5.955 ms` | **`0.463 ms`** |
| **`nvlddmkm.sys` 最高 DPC** | `7.466 ms` | `4.760 ms` | **`0.546 ms`** |
| **`Wdf01000.sys` 最高 DPC / ISR** | `2.704 ms` / `108.6 µs` | `7.364 ms` / `1,334.5 µs` | **`1.195 ms` / `108.0 µs`** |
| **`storport.sys` / `stornvme.sys`** | `1.191 ms` / `0.215 ms` | `0.434 ms` / `0.216 ms` | **`0.056 ms` / `0.030 ms`** |
| **`kbdhid.sys` 最高 DPC** | `0.008 ms` | `0.429 ms` | **`0.0065 ms`** |
| **`CPU 2` 每分钟中断时间** | `1.97 s/min` | **`4.97 s/min`** | **`0.42 s/min`（降 11.7x）** |
| **`CPU 1` 每分钟中断时间** | `1.75 s/min` | **`1.77 s/min`** | **`0.14 s/min`（降 12.5x）** |
| **`CPU 6` 每分钟中断时间** | `0.99 s/min` | **`1.24 s/min`** | **`0.39 s/min`（降 3.2x）** |

> [!WARNING]
> **重大实测踩坑复盘（必读！）**：  
> 初期方案曾同时将 `USB xHCI → CPU 8` 与 `RTX 3080 → CPU 10` 单核死绑。虽然 `LatencyMon` 与《无畏契约》25 分钟实战图形指标全绿（`nvlddmkm 0.571ms`、`Wdf01000 0.159ms`），但在后续高频实战中出现了**鼠标（1KHz 无线）+ 键盘（8KHz 磁轴）同时阻塞滞后、拉不动鼠标**的问题——换插任意后置 USB 口都无效，因为全主板后置 USB 口最终都汇入同一颗 `USB xHCI` 控制器！  
> **最终验证稳定的黄金方案**：
> 1. **解除 `USB xHCI` 单核死绑（恢复系统默认路由）**，**仅保留 `RTX 3080 → CPU 10` 独立隔离**；
> 2. **关闭外设底层 HID 注册表省电标志**（`EnhancedPowerManagementEnabled = 0`、`AllowIdleIrpInD3 = 0`——仅靠上层 WMI `MSPower_DeviceEnable` 不够！）；
> 3. **清除开机报错的孤儿虚拟 HID 驱动**（本例为系统事件 `Kernel-PnP 219` 报错的第三方电脑协同 `VhidUm` 虚拟键鼠驱动，不影响手机 ADB）；
> 4. **`Win32PrioritySeparation = 40`**（实测丝滑且无阻塞）。  
> **完成后画面依然极度流畅，键鼠阻塞彻底消失！**

### 最终封板验证：《无畏契约》55 分 54 秒实战（`USB xHCI` 默认 + `RTX 3080 → CPU 10` + `EPM/D3=0` + `Win32PrioritySeparation=40`）

| 指标 | 之前（`USB` 死绑 `CPU 8`，`25:15`） | **最终方案（`55:54`）** | 变化 |
| --- | --- | --- | --- |
| **`Highest ISR` (`Wdf01000`)** | `108.2 µs` | **`62.6 µs`** | **再降 42%** |
| **`Highest DPC` (`nvlddmkm`)** | `0.571 ms` | **`0.563 ms`**（隔离于 `CPU 10`） | 56 分钟全程全绿 |
| **`Wdf01000.sys`（8K 键盘 + 1K 鼠标）** | `0.159 ms` | **`0.132 ms`**（72 万次 ISR） | **再降 17%** |
| **`dxgkrnl.sys` 最高 DPC** | `0.347 ms` | **`0.357 ms`** | 极低 |
| **`storport` / `stornvme` / `tcpip`** | `0.049` / `0.033` / `0.097 ms` | **`0.072` / `0.041` / `0.089 ms`** | 极低 |
| **`kbdhid.sys`（8K 磁轴键盘）** | `0.015 ms` | **`0.0136 ms`** | 几乎零延迟 |
| **`Interrupt → Process` 最坏值** | `24,571 µs` | **`10,062 µs`** | **再降 59%** |

*释放 `USB xHCI` 单核死绑后，Windows 自动将高频 USB 中断均匀分摊至 `CPU 1 / 2 / 5 / 0 / 6`（最高仅 `0.085–0.132 ms`）；`RTX 3080` 独自在 `CPU 10` 处理 `9,383,178` 次图形 DPC（`304.8s`），其余 19 颗逻辑核中 17 颗最高 DPC `< 0.135 ms`。*

> *严谨说明：`56:56` 与 `5:04` 样本时长不同，极端尾部峰值受时长影响；但按分钟归一化的中断负载下降（`CPU 2` 降 11.7x、`CPU 1` 降 12.5x）以及后续长期实战验收，证明“**隔离 GPU、释放高回报率 USB xHCI、清掉底层 EPM/D3**”是最稳妥的工程解。*

---

## 快速开始（Administrator PowerShell）

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass

# 1. 一键备份当前系统状态（强烈建议同时手动创建 Windows 系统还原点）
.\scripts\02_backup.ps1

# 2. 只读全面体检（不改任何设置，报告写入 .\reports\）
.\scripts\01_audit.ps1

# 3. 跑 LatencyMon 采集基线：纯桌面 3 分钟 + 游戏内（不切屏）5-10 分钟
#    看清哪些核最拥堵、哪些核最空闲，再决定下一步！

# 4. 执行低风险精准清理（自动生成 rollback_cleanup.ps1）
.\scripts\03_cleanup_common.ps1 -ProfilePath .\profiles\my_pc_13600kf_z690.json

# 5. 中断拆核预览（只读不写入）
.\scripts\04_irq_split.ps1 -ProfilePath .\profiles\my_pc_13600kf_z690.json -WhatIfOnly

# 6. 确认无误后正式写入（自动生成 rollback_intpolicy.ps1），完成后重启电脑
.\scripts\04_irq_split.ps1 -ProfilePath .\profiles\my_pc_13600kf_z690.json

# 7.（可选）即时切换 Win32PrioritySeparation（无需重启，24 与 26 等效）
.\scripts\05_win32_priority.ps1 -Value 40
```

> 换其他配置电脑时，请复制 `profiles/example_generic.json`，按你自己的 `01_audit.ps1` 输出和 `LatencyMon` 空闲核填写 `deviceMatch` 与 `cpu`，**切勿盲抄别人的核心编号**。

---

## 目录结构

```text
fps-dpc-tuner/
├── scripts/
│   ├── 01_audit.ps1            # 通用只读体检（硬件/BIOS/USB拓扑/MSI/IRQ/网卡/省电/进程）
│   ├── 02_backup.ps1           # 通用备份 + 自动生成 rollback.ps1
│   ├── 03_cleanup_common.ps1   # 通用配置驱动清理（USB省电/底层EPM与D3/残留服务/虚拟音频/自更新）
│   ├── 04_irq_split.ps1        # 通用 IntPolicy 拆核（动态计算 8 字节小端 KAFFINITY）
│   └── 05_win32_priority.ps1   # Win32PrioritySeparation 即时切换器（无需重启）
├── profiles/
│   ├── my_pc_13600kf_z690.json # 作者专用实测验证配置（仅隔离 RTX 3080 -> CPU 10）
│   └── example_generic.json    # 通用模板
├── docs/
│   ├── METHODOLOGY.md          # 完整诊断 SOP、拆核原理与拓扑选核指南
│   └── BIOS_AND_USB_CHECKLIST.md # 物理 USB 避坑、BIOS 与反作弊红线清单
├── .gitignore                  # 默认忽略 reports/ 和 backups/，防止误传本机隐私
└── LICENSE                     # MIT
```

---

## 为什么直接改注册表就行，不用常驻“绑核软件”？

需要区分两种完全不同的“绑核”：

1. **硬件中断绑核（`IntPolicy` / 本仓库 `04_irq_split.ps1`）—— 零常驻软件**  
   微软 `IntPolicy.exe`、`GoInterruptPolicy`、`MSI Utility` 本质都是修改：  
   `HKLM\SYSTEM\CurrentControlSet\Enum\PCI\<设备ID>\Device Parameters\Interrupt Management\Affinity Policy`  
   写入 `DevicePolicy = 4`（`IrqPolicySpecifiedProcessors`）与 8 字节小端位掩码 `AssignmentSetOverride`（`KAFFINITY`）。重启后由 Windows PnP/HAL 直接配置 APIC/MSI 路由表——**零后台进程、零驱动注入、兼容主流内核反作弊**。
2. **用户态进程绑核（`Process Lasso` 等）—— 需要软件**  
   用于限制浏览器/语音等后台线程跑在 E-Core。**切勿强行修改带 ACE / Vanguard 等反作弊游戏进程本身的亲和性或优先级。**

---

## 避坑红线（实测排雷）

* **玩《三角洲行动》(ACE) 慎用 `Raw Accel`**：对 Vanguard 通常安全，但 ACE 社区存在大量误伤踢出 / 24h 封禁报告。
* **严禁强制开启 HPET**：确保 `bcdedit /enum` 中无 `useplatformclock`。
* **不要盲目改小 `MouseDataQueueSize`**：它是缓冲上限，改小不降延迟，高回报率反而容易丢包断触。
* **不要在 Win11 最新版套用老 Win10 攻略乱关 MPO**：会破坏现代 `Hardware: Independent Flip`。
* **内存 `tREFI 65535` 必须看温度**：三星 B-die 高温软错误会导致静默闪退/枪感发飘，必须过烤机双烤验证。
* **不要盲抄 `IntPolicy` 核号，且慎将高回报率外设（如 8K 键盘）的 `USB xHCI` 单核死绑**：实测仅隔离独显（如 `RTX 3080 → CPU 10`）而让 `USB xHCI` 保持系统默认，往往比同时死绑 GPU + USB 更稳定、不阻塞键鼠。
* **关闭 USB 省电别漏底层 HID 注册表**：除 WMI `MSPower_DeviceEnable` 外，设备参数下的 `EnhancedPowerManagementEnabled` 与 `AllowIdleIrpInD3` 也应一并置 `0`（已集成进 `03_cleanup_common.ps1`）。

---

## 为什么首选 PowerShell 而不是 Rust `.exe`？

对于以管理员权限修改 `HKLM`、电源属性和 PnP 设备的系统调优工具：
* **PowerShell 原生透明、零编译、一行可审计**：玩家绝不该随意以管理员权限运行来路不明的闭源 `.exe`（尤其装有内核反作弊的竞技 PC）。
* **后续 v2 Rust 方向（可选）**：如果未来想做跨平台/单文件工具，Rust 非常适合做 **纯只读分析器**（解析 `LatencyMon` 报告、自动输出每分钟归一化对比表和推荐 `profile.json`），再交给可审计的 PowerShell 脚本执行写入。

---

## 免责声明

修改注册表、禁用设备/服务与调整中断路由存在系统稳定性风险。执行任何写入前请务必先运行 `02_backup.ps1` 并创建 **Windows 系统还原点**。本工具不会修改反作弊组件或注入任何游戏进程。
