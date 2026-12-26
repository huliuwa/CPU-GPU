# ROG STRIX Z690-A GAMING WIFI D4（BIOS 4301）抄作业单

> 适用于 **i5-13600KF（微码 `0x12F`、`53P/41E/45R`、`SP=66`）+ 2×16GB 双面（2Rx8）三星 B-Die（`BL.9BWWR.300`）+ RTX 3080 10G**。  
> **改前必做**：`Tool → ASUS User Profile` 先保存一份已知稳定档到 Slot 1。

---

## 一、已生效设置总表

### 1. Resizable BAR（实测 `BAR1: 256 MiB → 16384 MiB`）

| 菜单路径 | 参数 | 设置值 |
|---|---|---|
| `高级 → PCI Subsystem Settings` | `大于 4G 地址空间解码`（Above 4G Decoding） | **`Enabled`** |
| `高级 → PCI Subsystem Settings` | `Re-Size BAR Support` | **`Enabled`** |
| `启动 → CSM` | `开启 CSM`（Launch CSM） | **`Disabled`** |
| `启动 → 安全启动菜单` | `操作系统类型` | **`Windows UEFI 模式`** |

### 2. 双面三星 B-Die 内存时序（DDR4-4000 Gear 1，`15-16-16-28-44 2T`，`MC ~1.510V`）

路径：`Ai Tweaker → DRAM Timing Control → Secondary Timings`

| 参数（华硕 BIOS 名） | 调整前 | **当前已验稳值** | 备注 |
|---|---:|---:|---|
| `DRAM RAS# to RAS# Delay L` (`tRRDL`) | `11` | **`4`** | 已过 TM5 Absolut |
| `DRAM RAS# to RAS# Delay S` (`tRRDS`) | `8` | **`4`** | B-Die 黄金值 |
| **`DRAM REF Cycle Time` (`tRFC`)** | **`700`** | **`340`** | **核心收益项（-51.4%）** |
| **`DRAM Refresh Interval` (`tREFI`)** | **`15600`** | **`65535`** | ⚠️ 夏天高温若不稳定退回 **`32768`** |
| `DRAM WRITE Recovery Time` (`tWR`) | Auto | **`16`** | 双面稳妥值 |
| `DRAM READ to PRE Time` (`tRTP`) | `12` | **`8`** | 已验稳 |
| **`DRAM FOUR ACT WIN Time` (`tFAW`)** | **`42`** | **`16`** | 定式 `4 × tRRDS = 16` |
| `DRAM WRITE to READ Delay L` (`tWTR_L`) | Auto | **`12`** | 稳妥值 |
| `DRAM WRITE to READ Delay S` (`tWTR_S`) | Auto | **`4`** | 稳妥值 |
| `DRAM Write Latency` (`tCWL`) | Auto | **`14`** | 搭配 CL15 |

> **电压安全提示**：`CPU System Agent Voltage (SA)` 维持 `1.382V`（**勿超 `1.40V`**）；无独立内存小风扇时建议 `DRAM Voltage` 长期控制在 **`≤ 1.50V`**（当前 BIOS 读数 `MC 电压 1.510V`）。

### 3. 可选收尾项（尚未改动）

- `Ai Tweaker → Min./Max. CPU Cache Ratio`（Ring）：当前 **`45`**，如想摸最后一点 1% Low 可先存 Slot 2，再尝试 **`46` → `47`** 并复跑 `TM5` + `Prime95`。

---

## 二、实拍已生效 BIOS 截图

| Resizable BAR 修改前 | Resizable BAR 开启后 |
|---|---|
| ![Above 4G & ReBAR Before](bios_photos/01_above4g_rebar_before.jpg) | ![ReBAR Enabled](bios_photos/02_rebar_enabled.jpg) |

| CSM 关闭 | Windows UEFI 模式 |
|---|---|
| ![CSM Disabled](bios_photos/03_csm_disabled.jpg) | ![Secure Boot UEFI](bios_photos/04_secure_boot_uefi.jpg) |

| 副时序页面 1（`tRRDL/S`、`tRFC`、`tREFI`） | 副时序页面 2（`tRTP`、`tFAW`、`tWTR_L/S`、`tCWL`） |
|---|---|
| ![Secondary Timings 1](bios_photos/05_secondary_timings_1.jpg) | ![Secondary Timings 2](bios_photos/06_secondary_timings_2.jpg) |
