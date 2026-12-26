# 全自动超频与 1080p 400Hz FPS 低延迟调优方案

## Goal Description

在**全程免进 BIOS、全自动执行**的前提下，针对你的主力硬件与 **1080p 400Hz 纯竞技 FPS（无畏契约 / 三角洲 / Apex 英雄，1% Low 稳帧优先）** 场景，完成以下闭环工作：

1. **完整备份现有参数与配置**（MSI Afterburner 曲线、Process Lasso 配置、电源方案、注册表游戏/GPU 项、NVIDIA 驱动配置文件与基准传感器快照），并生成一键回滚脚本。
2. **RTX 3080 10G 实战降压超频 + 显存超频**（结合 750W 非 ATX 3.0 电源瞬时峰值特征，放弃盲目拉满 430W，改走 0.875–0.925V 甜点平曲线 + 显存超频 + 功耗墙封顶 370–390W）。
3. **i5-13600KF 系统内调优（Intel XTU CLI）**（充分利用瓦尔基里 C360 360mm 水冷余量，优先检查 ASUS BIOS 4301 是否锁定电压偏移/CEP，在安全边界内调校 P/E 核倍频、Ring/Cache 频率、PL1/PL2 功耗墙与降压偏移）。
4. **反作弊安全的系统调度与驱动低延迟调优**（Process Lasso P-core 绑定、核心停驻/电源计划微调、NVIDIA 低延迟与稳频策略；严格避开会触发 Riot Vanguard / ACE / EAC 冲突的常驻底层驱动）。
5. **均衡扎实档（30–45 分钟）多阶段压力测试与前后性能对比**（零 WHEA 硬件报错、零 TDR 驱动重置、零时钟拉伸/性能倒挂、内存/IMC 稳定性校验）。

### 当前已探明硬件与软件基线

| 项目 | 当前检测结果 | 调优关键影响 |
|---|---|---|
| CPU | Intel Core i5-13600KF（6P + 8E，14C/20T） | 1080p 400Hz 场景核心瓶颈：单核高频、Ring/Cache 延迟、大小核调度 |
| 散热 | 瓦尔基里 C360（360mm 一体水冷） | CPU 压制能力充裕，允许较高 PL1/PL2 释放 |
| 主板 / BIOS | ROG STRIX Z690-A GAMING WIFI D4 / BIOS `4301`（2025-04-29） | 新微码可能默认开启 Undervolt Protection / IA CEP，需以 XTU 实测为准 |
| 内存 | 2×16GB 宏碁 `BL.9BWWR.300` @ DDR4-4000 MT/s | 免进 BIOS 无法改时序，本次做 **Gear1/2 与延迟审计 + TM5 稳定性验证** |
| 显卡 | 微星 RTX 3080 10G（`0x38971462`，VBIOS `94.02.71.40.69`） | 默认 370W / 上限 430W；**BAR1 = 256 MiB（Resizable BAR 未开启）** |
| 电源 | 艾湃电竞 GTR-750W 金牌全模 ATX | **非 ATX 3.0**，需严控 RTX 3080 瞬时功率尖峰，避免触发 OCP/OPP 断电 |
| 系统 / 虚拟化 | Win11 Pro for Workstations（26300）/ **VBS=0 已关闭** | 有利于游戏帧率与 Intel XTU 正常运行 |
| 电源方案 / HAGS | `卓越性能`（激活）/ HAGS `HwSchMode=2`（已开）/ 游戏模式（已开） | 基线良好，后续核查 Core Parking / CPU 最短唤醒延迟 |
| 已有 Afterburner 状态 | `[Startup]` **为空（开机未生效）**；`Profile1`/`Profile2` 存有旧曲线 | 旧曲线在 900–1050mV 区间反而略低于 Defaults（1785 vs 1800MHz），先完整备份后再替换 |
| 已定位游戏 | `Apex Legends`（`r5apex_dx12.exe`）、`Delta Force`（`DeltaForceClient.exe`） | 执行阶段再检索定位无畏契约路径 |
| 现有工具 | `MSI Afterburner 4.6.6`、`RTSS 7.3.7`、`Process Lasso`、`CapFrameX 1.9.0`、图吧工具箱（含 `HWiNFO64`、`Prime95`、`LinX`、`wPrime`、`TM5`+`anta777`、`FurMark_win64`、`AIDA64`、`CPU-Z`、`GPU-Z`、`nvidiaProfileInspector`） | 仅需补充官方 `Intel XTU 7.14.2.69`、`Cinebench R23`（可选升级 `HWiNFO64 8.70`） |

---

## User Review Required

> [!WARNING]
> **需要一次 UAC 管理员提权确认**：当前执行终端为非管理员权限（`IsAdmin: False`）。调整电源墙（`nvidia-smi -pl`）、安装/调用 Intel XTU CLI（`XtuCLI.exe`）、读取完整 HWiNFO64 传感器、修改电源计划与 Process Lasso 配置时，Windows 会弹出 UAC 确认或需要你在提权会话中放行。

> [!CAUTION]
> **电源与瞬时峰值红线（750W ATX 2.x）**：Ampere 架构 RTX 3080 在毫秒级负载跳变时可产生 2×–2.5× 标称功耗尖峰。本方案将 **RTX 3080 功耗墙硬封顶于 370W–390W（严禁拉满 430W）**，并优先采用 **0.875–0.925V 降压平曲线**——实战游戏稳频往往更高、温度更低，同时避免整机触及 750W 电源过流保护。

> [!IMPORTANT]
> **反作弊兼容性红线（Vanguard / ACE / EAC）**：执行完成后，**不会**在后台残留 `ThrottleStop` / `WinRing0` / `RWEverything` 等易被反作弊拦截的底层内核驱动；所有常驻/开机自启项仅限官方签名/主流白名单组件（`Intel XTU`、`MSI Afterburner`、`Process Lasso`、`NVIDIA 驱动`）。

> [!NOTE]
> **BIOS 级客观边界说明（仅作记录，不要求你进 BIOS）**：
> 1. 内存小参、Gear 1/2 切换与 **Resizable BAR（当前未开启，BAR1=256 MiB）** 只能在 BIOS 中修改。本方案会实测并记录当前延迟/带宽与是否处于 Gear 2，方便你未来若想再进一步提升时参考。
> 2. 若 ASUS BIOS `4301` 默认开启了 **Undervolt Protection (UVP)** 导致 XTU 禁止调整电压偏移，方案将自动降级为"仅调整解锁的倍频/功耗墙/Ring 频率（如有）+ 优化调度与 GPU"，绝不强行绕过保护。

---

## Architecture & Workflow

```mermaid
flowchart TD
    A["Phase 0: 全量备份现有配置<br/>与一键回滚脚本"] --> B["Phase 1: 安装 XTU / Cinebench R23<br/>采集基线跑分与传感器"]
    B --> C["Phase 2: GPU 降压超频 + 显存超频<br/>(0.875-0.925V 平曲线, PL≤390W)"]
    C --> D["Phase 3: CPU XTU 调优<br/>(检测 UVP/CEP, 调 PL/倍频/Ring/偏移)"]
    D --> E["Phase 4: 反作弊安全系统调优<br/>(Process Lasso P核 + 电源/核心停驻 + NV低延迟)"]
    E --> F["Phase 5: 30-45分钟多阶段压测<br/>(CPU + GPU + 内存 + 瞬态切载)"]
    F -->|"出现报错/掉频/WHEA"| G["自动回退一档并重测"]
    G --> F
    F -->|"全项通过"| H["Phase 6: 写入开机自启<br/>+ 前后对比报告 Walkthrough"]
```

---

## Proposed Changes

### Workspace & Backup Layout（无损隔离）

#### [NEW] `c:\Users\Administrator\Desktop\Gemini\超频\backup_20261226\`
执行前第一时间落盘以下原始快照，确保任何改动均可 100% 还原：
- `MSI_Afterburner_Profiles\`：完整复制 `D:\MSI Afterburner\Profiles\`（保留原始 `Profile1`、`Profile2`、`Defaults` 与 `MSIAfterburner.cfg`）。
- `ProcessLasso\prolasso.ini`：备份 `C:\ProgramData\ProcessLasso\config\prolasso.ini`。
- `power_scheme_backup.pow` & `power_settings.txt`：`powercfg /export` 导出当前激活的 `卓越性能` 方案与 `powercfg /q` 明细。
- `nvidia_driver_backup.nip`：通过 `nvidiaProfileInspector` 导出当前全局 NVIDIA 驱动配置（及 `nvidia-smi -q` 输出）。
- `registry_backup\`：导出 `HwSchMode`（HAGS）、`GameBar`、电源相关键值 `.reg` 文件。
- `xtu_baseline.txt`：安装 Intel XTU 后第一时间读取并保存默认全部可调项（`XtuCLI.exe -t -id ...`）。

#### [NEW] `c:\Users\Administrator\Desktop\Gemini\超频\scripts\rollback_defaults.ps1`
一键恢复默认脚本：
1. 还原 `nvidia-smi -pl 370` 与 Afterburner 默认配置文件并清空 `[Startup]` 自启项。
2. 复位 Intel XTU 为默认配置（`XtuCLI.exe` 恢复默认值并删除开机任务）。
3. 还原 `prolasso.ini`、原始电源方案与 `nvidia_driver_backup.nip`。
4. 验证并打印所有已恢复参数状态。

#### [NEW] `D:\OC_Lab\`
集中存放下载的工具日志、压测 CSV（HWiNFO64）、Cinebench R23 得分日志、CapFrameX/FurMark/TM5 结果，避免污染桌面和系统盘。

---

### Phase 1: 工具准备与基线体检

通过官方 `winget` 安装缺失工具（若 `winget` 需提权则弹窗确认）：
- `Intel.IntelExtremeTuningUtility`（`7.14.2.69`，官方支持 13 代酷睿，提供 `XtuCLI.exe` 全自动脚本调参）
- `Maxon.CinebenchR23`（`23.200`，检验 CPU 单/多核性能与是否存在降压时钟拉伸 Clock Stretching）
- `REALiX.HWiNFO`（`8.70`，或复用图吧工具箱内 2025-11 版 `HWiNFO64.exe`）用于 CSV 全程传感器记录（CPU Package Temp、P/E Effective Clock、Vcore、VR VOUT、Power、Thermal/Power/Current Throttling、GPU Core/Hotspot/Memory Junction Temp、GPU Power/Clocks、PerfCap Reason、WHEA Errors）。

基线采集项目：
1. CPU-Z / HWiNFO64 静态拓扑：确认当前 DDR4-4000 是 **Gear 1 还是 Gear 2**、主时序 CL/tRCD/tRP/tRAS、默认 P-core/E-core/Ring 频率、默认 PL1/PL2/Tau 与微码版本。
2. `AIDA64` 内存与缓存基准（读取/写入/复制/延迟 ns，记录基线）。
3. `Cinebench R23` 多核 1 轮 + 单核基线（记录分数与有效频率/温度/功耗）。
4. `FurMark_win64` / `GpuTest` 1080p 5 分钟基线（记录 GPU 实际 Boost 频率、电压、功耗、核心/热点/显存温度、风扇转速）。
5. 核查 Windows 事件日志基线中的 `WHEA-Logger`（Event ID 17/18/19）与 `Display`（Event ID 4101 TDR）计数。

---

### Phase 2: GPU（RTX 3080 10G）降压超频 + 显存调优

针对 **1080p 400Hz FPS 稳帧 + 750W 电源安全边界** 的具体策略：
1. **功耗与温度墙**：`Power Limit` 先维持 **100%（370W）** 起步，仅在实测高负载确有触墙且整机温度/电压余量充裕时上探至 **105%（~388–390W）**，**绝不触碰 430W**。
2. **VF 曲线寻优（降压平曲线，避免 FPS 中轻载跳频抖动）**：
   - 使用脚本解析并写入 Afterburner 标准 `VFCurve` 二进制格式（**同步保存到新 Profile3 并保留原 Profile1/2 备份**，重载 Afterburner 生效）：
   - 阶梯测试目标点：`0.875V @ 1890–1920 MHz` → `0.900V @ 1935–1965 MHz` → `0.925V @ 1965–2010 MHz`（每档按 +15MHz GPU Boost bin 步进）。
   - 验收原则：比较 **实测稳态有效频率、核心/热点温差（控制 Hotspot < 95°C、Core < 76°C）、功耗（目标 310–360W）、帧时间方差**；选取 FPS 场景频率最稳且零崩溃的最优甜点。
3. **显存超频（GDDR6X 纠错防倒挂检验）**：
   - 阶梯：`+0`（基线）→ `+400` → `+600` → `+800` → `+1000 MHz`（有效速率最高 ~21 Gbps 附近）。
   - **GDDR6X 带有错误重传纠错机制，超太高不会立刻花屏但性能会倒挂！** 每档必须用实际基准分数（3D/FurMark/GpuTest 帧率与显存吞吐）校验，一旦性能增长停滞或回落即退回前一档再降 `100–200 MHz` 作为长期稳定余量。
4. **风扇曲线优化**：设定平滑自定义风扇曲线（55°C→45%、65°C→60%、72°C→75%、78°C→88%、82°C→100%），兼顾压低 Hotspot/GDDR6X 显存结温与日常噪音。

---

### Phase 3: CPU（i5-13600KF）Intel XTU CLI 调优

1. 首先通过 `XtuCLI.exe` 枚举 BIOS `4301` 实际开放的可调参数（检查是否存在 Undervolt Protection / OC Lock）。
2. **分项渐进调优（每步均以 Cinebench R23 得分 + Effective Clock 比对，严防 IA CEP 时钟拉伸）**：
   - **功耗与电流墙**：在瓦尔基里 C360 压制下，将 `PL1 / PL2` 调至合理高释放值（如 `181W–220W`，Turbo Time Window `Tau` 放宽），确保游戏及重负载绝不撞功耗墙降频。
   - **P-core / E-core 倍频**：
     - P-core 优先针对 1080p 400Hz 竞技场景优化（默认全核 5.1GHz → 尝试 `52x–53x` 全核及轻载高倍频，视温度与电压余量而定，绝不越过安全 Vcore 红线 `≤ 1.38V` 负载下）。
     - E-core 维持稳定或小幅优化（`39x–41x`），避免无效拉高电压拖累 P-core 与散热余量。
   - **Cache / Ring Ratio**：对无畏契约 / Apex / 三角洲的 **1% Low** 收益显著，默认基础上尝试 `+1`～`+2` 档位（如稳住 `4.5–4.7 GHz`），同步做稳定性验证。
   - **Core Voltage Offset（仅在 BIOS 未锁 UVP 时执行）**：`-0.025V` → `-0.050V` → `-0.075V` 逐步下探；**一旦出现 Cinebench R23 分数不升反降（CEP 触发时钟拉伸），立即回调至最佳甜点或关闭电压偏移**。

---

### Phase 4: 反作弊安全的系统调度与驱动低延迟调优

所有改动均先行备份、可一键还原，且**零常驻违规驱动**：
1. **定位三款主力游戏可执行文件**：已有 `r5apex_dx12.exe`、`DeltaForceClient.exe`，执行时补充检索无畏契约 `VALORANT-Win64-Shipping.exe`。
2. **Process Lasso 精准调优（`prolasso.ini`）**：
   - 为三款 FPS 游戏配置仅绑定 **P-core 物理/逻辑核心（CPU 0–11，避开 E-core 12–19 调度抖动）**；*注：Vanguard/ACE/EAC 若限制外部进程实时改亲和性，则实测验证规则是否生效或无副作用，若冲突立即剔除该游戏规则并记录。*
   - 将游戏进程排除在 ProBalance 抑制之外，并在运行游戏时保持高性能电源档位，避免后台软件抢占主渲染线程。
   - 保持 `OocOn` 按需优化（避免激进降权系统关键音频/输入线程）。
3. **电源计划与核心停驻（Ultimate Performance）**：
   - 检查并确保 `CPMINCORES`（最小核心停驻率）设为 `100%`（避免竞技游戏中 P-core 休眠唤醒微卡顿）、USB 选择性挂起关闭、PCIe 链接状态电源管理设为关闭。
4. **NVIDIA 驱动低延迟检查（`nvidiaProfileInspector`）**：
   - 导出备份后检查全局/游戏配置：电源管理模式 = `Prefer Maximum Performance`（防止 1080p 轻载 FPS 游戏中显卡降频掉帧）、Shader Cache 大小建议设 `10GB` 或 `Unlimited`（改善 Apex/三角洲着色器编译卡顿）、低延迟模式（对支持 Reflex 的无畏契约/Apex 以游戏内 Reflex 为准，避免冲突）。

---

## Verification Plan（均衡扎实档：30–45 分钟多阶段压测）

### Automated Tests（全程 HWiNFO64 CSV 监控记录 + 事件日志自动审计）

| 阶段 | 工具与测试项 | 时长 | 核心通过门槛 |
|---|---|---|---|
| **S1: CPU 峰值性能与时钟拉伸检测** | `Cinebench R23`（多核 10 分钟循环 + 单核） | ~12 分钟 | CPU Package ≤ `90°C`；无热降频；多核有效频率 = 目标频率（无 CEP 拉伸） |
| **S2: CPU + 内存/IMC 严苛算力验证** | `Prime95`（Small/Blend）或 `LinX` 分阶段测试 | ~10 分钟 | 零 Worker 错误 / 零蓝屏；Package ≤ `92°C`；VRM 温度健康 |
| **S3: 内存与控制器快速校验** | `TM5`（`1usmus v3` 或 `Absolut @ anta777` 快速轮次） | ~10 分钟 | **0 Errors**（若发现原 BIOS DDR4-4000 本身有报错会立即告警报告） |
| **S4: GPU 满载 + 显存稳定 + 双烤瞬态** | `FurMark_win64`（1080p）+ `wPrime`/CPU 中负载交替脉冲 | ~10 分钟 | Core ≤ `78°C`、Hotspot ≤ `95°C`、显存结温安全；功率 ≤ `390W`；无花屏/闪烁/TDR |
| **S5: 系统事件日志终审** | PowerShell 读取 `System` 日志（`WHEA-Logger` & `Display 4101`） | ~1 分钟 | 新增 `WHEA` 事件 = **0**；新增 `nvlddmkm`/TDR 重置 = **0** |

### Persistence & Final Deliverable
- 通过全部压测门槛后：
  - 将最终稳定 GPU 曲线与风扇策略写入 MSI Afterburner `[Startup]`（并开启最小化开机应用）。
  - 将最终稳定 CPU 参数设为 XTU 开机自启任务（经 Windows Task Scheduler 静默应用，或使用 XTU 自带启动项）。
  - 保存 `rollback_defaults.ps1` 与全部前后对比数据，并输出 `walkthrough.md` 报告（含基线 vs 调优后温度/功耗/频率/Cinebench/AIDA64/3D 帧率对比表、发现的 BIOS 潜力项如 ReBAR/Gear 模式建议）。

### Manual Verification（完成后由你顺手验证）
- 实际游玩 **无畏契约 / 三角洲 / Apex 英雄** 各 1–2 局（确认 Vanguard / ACE / EAC 启动正常、无报错弹窗，感受 1% Low 稳帧与风扇噪音）。
- 若后续想进一步榨干最后 5–10% 的 FPS 1% Low，可参考报告中的可选 BIOS 建议（例如开启 Resizable BAR 与核查 DDR4-4000 Gear 1/2）。
