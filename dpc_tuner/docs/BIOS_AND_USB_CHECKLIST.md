# 物理 USB、BIOS 与反作弊红线通用清单

## 一、物理 USB 接线避坑

* **避开板载集线器芯片**：许多主板（例如 ASUS ROG STRIX Z690-A GAMING WIFI D4）后置某一组蓝色 USB 3.2 Gen 1 口经过一颗 `ASMedia ASM1074` 一分四集线器芯片。
  * **做法**：鼠标（或无线接收器延长线，距鼠标 15–20cm、远离路由器）与磁轴键盘插 **主板原生直连口**；USB 耳机、摄像头、杂项外设放 Hub 口。
  * **验证**：运行 `scripts/01_audit.ps1` 第 5 节（或使用 `UsbTreeView`），确认键鼠显示 `[OK Root直连]` 而非 `[!! 经由 Hub]`。
* **切记切换有线/无线模式后重检 USB 省电**：鼠标有线模式和无线接收器往往有不同的 `PID`，新接入时 Windows 会重新默认勾选“允许关闭以节能”。

---

## 二、板载声卡与网卡

* **板载 `Realtek ALC4080`**：本质是走主板内部 **USB 2.0 总线** 的 USB 声卡，与鼠标共用 xHCI 控制器。
  * 若使用 3.5mm 直推：刷最新主板厂商音频 FW、锁定 `24 位 / 48000 Hz`、关全部音频增强与空间音效。
  * 若全程只用 USB 耳机/独立声卡：可考虑直接在 BIOS 里禁用板载音频，减轻 USB 控制器干扰。
* **板载 Intel `I225-V` / `I226-V` 网卡**：关闭 `EEE`、`Gigabit Lite`、节电模式、`Flow Control`；`Interrupt Moderation` 设 `Disabled` 后需实测网络 Jitter 与丢包再决定是否保留。

---

## 三、UEFI BIOS 一次性核对表

（保持你已验证稳定的 CPU / 内存超频不变，一般建议保留 E-Core 开启，靠系统层解耦。）

| 类别 | 设置项 | 建议值 | 说明 |
| --- | --- | --- | --- |
| CPU 电源 | `CPU C-states` | `Disabled` | 定频定压玩家推荐关闭，减少唤醒抖动 |
| 总线节能 | `PCIe Native Power Mgmt` / `Native ASPM` / `DMI ASPM` / `PCH ASPM & L1 Substates` | `Disabled` | 禁止显卡与南桥链路进省电态 |
| 无用硬件 | 未使用的 Wi-Fi / 蓝牙 / 空置 SATA / 串口 / 闲置板载声卡 | `Disabled` | 减少无用轮询与中断 |
| 厂商软件 | `Tool → Armoury Crate Download`（华硕等主板类似项） | `Disabled` | 防止卸载后自动回装 |
| 风扇控制 | `Q-Fan` / Smart Fan | BIOS 接管 | 零后台占用替代厂商风扇软件 |
| 内存时序 | `Gear Mode` / `tREFI` / `tRFC` | 确认 `Gear 1` | **切勿盲拉 `tREFI 65535`**；除非跑过 TM5 + GPU 双烤确认内存温度稳定低于 45–48°C |
| 反作弊 | `TPM 2.0` / `Secure Boot` | 按游戏要求开启 | 无畏契约（Vanguard）刚需；若报 `VAN9003` 开启 Secure Boot（`Windows UEFI mode`）无延迟负面影响 |

---

## 四、显示管线与页面文件

* **图形设置**：开启 **HAGS（硬件加速 GPU 计划）** 与 **窗口化游戏优化**；Win11 最新版 **保留 MPO**。
* **清空覆盖层**：关闭 NVIDIA App 覆盖/即时回放、Discord 覆盖、Xbox Game Bar 后台录制，保证 `Hardware: Independent Flip`。
* **限帧策略**：高刷屏（如 360Hz/400Hz）务必按游戏把 GPU 满载占用压至 **85%–90%**，关闭 V-Sync，支持的游戏开启 **NVIDIA Reflex 开启 + 增强**（NV 控制面板低延迟模式设为 `关`）。
* **页面文件（`pagefile.sys`）**：32GB 内存也不建议压太小（例如 2GB），UE5 大地图游戏建议保持 **系统托管** 或 **`4096–8192 MB`** 避免提交内存紧张。
