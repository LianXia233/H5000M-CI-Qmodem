<div align="center">

# 🚀 H5000M & AP3000M & X86_64 · ImmortalWrt 定制固件

**基于 ImmortalWrt 主线源码 · 专为 5G CPE、Wi-Fi 路由器与软路由量身打造的自动化云编译生态**

[![ImmortalWrt Master](https://img.shields.io/badge/ImmortalWrt-master%20(Mainline)-brightgreen?logo=openwrt&logoColor=white&style=flat-square)](https://github.com/immortalwrt/immortalwrt)
[![MediaTek Filogic](https://img.shields.io/badge/Platform-MediaTek%20Filogic-FF6B35?style=flat-square)](#-一-硬件支持与固件矩阵)
[![x86_64](https://img.shields.io/badge/Platform-x86__64-informational?style=flat-square)](#-一-硬件支持与固件矩阵)
[![Cellular QModem](https://img.shields.io/badge/Modem-QModem%20%7C%20Modem%20Pro-8b5cf6?style=flat-square)](#-二-模组方案对比与选型)
[![CI Build](https://img.shields.io/github/actions/workflow/status/LianXia233/H5000M-CI-Qmodem/WRT-BUILD.yml?branch=main&label=CI%20Build&style=flat-square&logo=githubactions&logoColor=white)](https://github.com/LianXia233/H5000M-CI-Qmodem/actions)
[![License](https://img.shields.io/badge/License-GPL--3.0-blue?style=flat-square&logo=gnu&logoColor=white)](LICENSE)

<p align="center">
  <b>全面支持 Hiveton H5000M（MT7987A + MT7996E + MT5700M）、AirPi AP3000M（MT7981B）与通用 X86_64 设备</b><br>
  集成 QModem Next 现代化前端、经典 QModem 与 Modem Pro 统一模组方案，提供一键在线无损 OTA 升级
</p>

</div>

---

## 🌟 核心特性亮点

- ⚡ **纯正官方主线与定制分支融合**：QModem 全系配置直接对接 [immortalwrt/immortalwrt](https://github.com/immortalwrt/immortalwrt) 官方 `master` 主线分支；Modem Pro 方案则基于成熟稳定的 [VIKINGYFY/immortalwrt](https://github.com/VIKINGYFY/immortalwrt) `owrt` 分支构建。
- 📶 **QModem 双前端架构**：
  - **`*-qmodem-next`（现代版）**：采用全响应式 JavaScript 现代前端，集成 `sms-forwarder-next` 短信转发中心，交互丝滑。
  - **`*-qmodem`（传统版）**：经典 LuCI 架构与深度汉化界面，配合 `sms-tool` 原生命令行工具，稳定高效。
- 🛰️ **Modem Pro 统一模组方案（H5000M / AP3000M 专享）**：提供 `H5000M-modem-pro` 与 `AP3000M-modem-pro` 独立配置，引入 [modem-pro-unified](https://github.com/LianXia233/modem-pro-unified) 栈——由 Rust 守护进程 `modemd` 原生接管 QMI/MBIM 拨号，搭配 ucode 世代 LuCI 界面，彻底剥离 QModem 冗余组件。
- 🔄 **硬件级在线 OTA 升级 (`luci-app-online-upgrade`)**：固件内置设备特征唯一锚点，自动识别并匹配对应 Release，支持保留配置无缝一键直升，内置国内加速镜像。
- 🛠️ **AP3000M 射频自动注入**：采用开源 `mt76` 驱动栈，首次启动自动灌装 EEPROM 校准数据并绑定物理 MAC，彻底根治出厂 factory 分区丢失导致无 Wi-Fi 的难题。
- ❄️ **CPE 专属硬件控制套件**：集成 CPU + 基带双温区风扇 PWM 阶梯调速、网络模式秒级切换与双链路故障倒换。

---

## 🎯 一、 硬件支持与固件矩阵

| 目标机型 | 平台架构 / 核心 SoC | 硬件形态与特性 | Wi-Fi 驱动栈 | 源码基线与分支 |
| :--- | :--- | :--- | :---: | :--- |
| **`H5000M`** | MediaTek Filogic (MT7987A + MT7996E) | Hiveton H5000M 5G CPE（鼎桥 MT5700M） | ✅ Wi-Fi 7 (BE) | QModem: `immortalwrt` (`master`)<br>Modem Pro: `VIKINGYFY` (`owrt`) |
| **`AP3000M`** | MediaTek Filogic (MT7981B + MT7976C) | AirPi AP3000M Wi-Fi 6 路由器 | ✅ Wi-Fi 6 (AX · mt76) | QModem: `immortalwrt` (`master`)<br>Modem Pro: `VIKINGYFY` (`owrt`) |
| **`X86`** | x86_64 通用架构 | 工控机 / 软路由 / 物理 PC / 虚拟机 | — | `immortalwrt/immortalwrt` (`master`) |

### 固件产物命名规则

Release 产物统一按 `机型-模组插件-编译日期[-镜像类型].扩展名` 命名：
`机型-模组插件` 即编译配置名 `WRT_CONFIG`（如 `H5000M-qmodem-next`），
编译日期取构建当天 `YYYYMMDD`（`Asia/Shanghai`）。仅凭文件名即可分辨同机型的
QModem Next / QModem / Modem Pro 三套变体，无需再对照 Release 标签。

**Release 只发布可直接刷写的完整固件**，命名示例：

| 产物 | 文件名示例 |
| :--- | :--- |
| MTK sysupgrade 固件（Next） | `H5000M-qmodem-next-20261109-sysupgrade.bin` |
| MTK sysupgrade 固件（传统版） | `H5000M-qmodem-20261109-sysupgrade.bin` |
| MTK sysupgrade 固件（Modem Pro） | `H5000M-modem-pro-20261109-sysupgrade.bin` |
| X86 UEFI 镜像 | `X86-qmodem-next-20261109-combined-efi.img.gz` |
| X86 Legacy BIOS 镜像 | `X86-qmodem-next-20261109-combined.img.gz` |
| X86 VMware 虚拟磁盘（UEFI / BIOS） | `X86-qmodem-next-20261109-combined-efi.vmdk` / `-combined.vmdk` |
| X86 ISO 镜像（UEFI / BIOS） | `X86-qmodem-next-20261109-image-efi.iso` / `-image.iso` |

- **镜像类型后缀不可省**：X86 单次构建产出 6 个完整镜像（EFI / BIOS 的
  `img.gz`、`vmdk`、`iso`），去掉后会互相覆盖；
- 源码仓库、分支、`wifi-yes` 与精确到秒的时间戳不再塞进文件名，仍完整保留在
  Release 标签与描述中；
- Release 标签格式不变：`<配置名>-<源码owner>-<分支>-<YY.MM.DD-HH.MM.SS>`。

#### 非固件文件过滤

`Package Firmware` 按镜像类型白名单精确挑选，**以下文件只留在构建机、不进 Release**：

| 类别 | 典型文件 | 不发布的原因 |
| :--- | :--- | :--- |
| 文本元数据 | `*.manifest`、`*.config.txt`、`*.buildinfo`、`*.json`、`sha256sums` | 构建期已把内核版本 / 插件列表写进 Release 描述，无需再附文件 |
| 内核 / 根文件系统散件 | `*-kernel.bin`、`*-rootfs.img.gz`、`*-rootfs.tar.gz`、`*-targz-rootfs.tar.gz` | 单独不可刷写，仅供开发者二次拼包 |
| 引导辅助小 bin | `mt798x-ram-*-bl2.bin` 等 DDR 训练辅助镜像 | 不可直接刷写；旧的「<2MB 即非固件」体积启发式会漏掉大体积辅助文件、误删小体积合法固件 |

CI 另有两道闸门兜底：打包结束前自检 `upload/` 非空且每个文件都命中固件文件名
白名单，不满足即构建失败；`softprops/action-gh-release` 的 `files` 也只列白名单
glob。删除 manifest 之前已把内核版本与插件列表写入 `GITHUB_ENV`，Release 描述不受影响。

---

## ⚙️ 默认出厂网络配置

系统出厂参数由 [`Config/OWRT-DEFAULT.txt`](./Config/OWRT-DEFAULT.txt) 声明管理，可在编译时直接读取注入：

| 配置项 | 默认出厂值 | 说明 |
| :--- | :--- | :--- |
| **后台管理地址** | `192.168.10.1` | Web 管理页面 IPv4 入口 |
| **管理登录账号/密码** | `root` / **空（无密码）** | 首次进入后建议设置强密码 |
| **系统主机名** | `OWRT` | 本地局域网主机标识符 |
| **默认 Wi-Fi SSID** | `OWRT` | 2.4G 与 5G 双频合一名称 |
| **默认 Wi-Fi 密钥** | `12345678` | WPA/WPA2 混合加密 |
| **频宽规格（WiFi 6 · AP3000M）** | 2.4G `40MHz` · 5G `160MHz` | 802.11ax（HE），双频并发无线高吞吐 |
| **频宽规格（WiFi 7 · H5000M）** | 2.4G `40MHz` · 5G `160MHz` | 802.11be（EHT），双频设备 5G 上限 160MHz |
| **时区与国家代码** | `CST-8` (`Asia/Shanghai`) / `CN` | 保证时钟对齐与合规无线信道 |
| **默认 NTP 服务器** | `ntp.tencent.com` · `time.cloudflare.com` · `ntp.aliyun.com` | 构建期写入 `config_generate`，出厂 `system.ntp.server` 仅保留这三台，上游其它默认 NTP 全部删除 |

---

## 🧩 二、 模组方案对比与选型

针对不同用户的操作习惯与架构偏好，项目提供三套并列互斥的固件变体：

### 1. QModem 方案对比 (`*-qmodem-next` vs `*-qmodem`)

| 评估维度 | `*-qmodem-next`（现代版） | `*-qmodem`（传统版） |
| :--- | :--- | :--- |
| **前端架构** | 响应式现代化 JavaScript 组件，UI 流畅无重载刷新 | 经典 LuCI CBI / JS 表单页面 |
| **短消息生态** | 深度整合 `sms-forwarder-next` 现代转发中心 | 配合 `sms-tool` 与 `sms-tool_q` 基础管理 |
| **本地化方案** | 现代化模块原生国际化设计 | 完整匹配 `luci-i18n-qmodem-zh-cn` 语言包 |
| **共用核心** | 统一搭载 `qmodem` 核心引擎、`ubus-at-daemon` 与通用 QMI 驱动栈 | 同左 |
| **隔离策略** | 锁定 `kmod-usb-net-qmi-wwan`，两套前端在固件中绝不交叉混编 | 同左 |

### 2. Modem Pro 统一模组方案 (`*-modem-pro`，MTK 机型专享)

`H5000M-modem-pro` 与 `AP3000M-modem-pro` 是独立演进的第三套方案，完全剥离 QModem：

| 评估维度 | `*-modem-pro` 方案特征 |
| :--- | :--- |
| **支持机型** | `H5000M-modem-pro`（MT7987A）与 `AP3000M-modem-pro`（MT7981B） |
| **源码分支** | 基于 `VIKINGYFY/immortalwrt` 的 `owrt` 稳定分支构建 |
| **拨号与管控栈** | [modem-pro-unified](https://github.com/LianXia233/modem-pro-unified) 统一栈，单一顶层包 `modem-pro` |
| **后端引擎** | **Rust 守护进程 `modemd`**，原生处理 QMI / MBIM 协议拨号，经 netifd 协议纳管 |
| **前端交互** | ucode / JS 现代 LuCI 前端（菜单：**移动网络 → 5G 终端**），由 `modemd` 提供高性能 ubus 接口 |
| **与 QModem 关系** | **彻底剔除 QModem**：Next 前端、传统前端、通用界面与 `qmodem` 底层全数移除，零代码冗余 |
| **编译机制** | 宿主 rustup 直编（`MODEM_PRO_HOST_RUST=1`），跳过 feeds 源码编译 rust/host，秒级构建 |

> [!WARNING]
> **AP3000M 固件互刷注意（网口映射相反）**：
> `AP3000M-qmodem-next` / `AP3000M-qmodem`（基于官方 `master`）与 `AP3000M-modem-pro`（基于 `VIKINGYFY/owrt`）两套源码对 AP3000M 的 **LAN / WAN 网口映射是相反的**！在两类固件之间互刷后，若发现无法上网或无法打开后台，只需将原 LAN 口的网线换插到 WAN 口（或反之）即可，系统内部配置无需修改。

---

## 🛠️ 三、 核心专属套件详解

### 1. 固件在线 OTA 升级 (`luci-app-online-upgrade`)

全机型（H5000M / AP3000M / X86 共 8 个配置）默认内置 v2 版本（Rust 后端 + rpcd 接口），
源码取自 [LianXia233/luci-app-online-upgrade](https://github.com/LianXia233/luci-app-online-upgrade)：

- **按机型锁定升级源**：构建期由 `Scripts/OnlineUpgradePreset.sh` 生成
  `/etc/config/online-upgrade`，其中 `repo` / `tag` / `firmware_pattern` 与本次产物一一对应，
  不会把 X86 的镜像刷进 MTK 机型；
- **资产名精确匹配**：`firmware_pattern` 直接锚定编译配置名
  （如 `^H5000M-qmodem-next-[0-9]+-sysupgrade\.bin$`），X86 固定取 UEFI 镜像
  `^X86-qmodem-next-[0-9]+-combined-efi\.img\.gz$`；配置名含机型与模组插件，
  因此同机型三套变体之间不会互相误匹配；
- **国内下载加速**：预设 `proxy` 为 `https://gh.acg2.mom/`，配合 Rust 后端的
  分块并发下载（`dl_workers` / `dl_chunk_mb` / `dl_stall_sec` / `dl_retries`）；
- **自动重装守卫与安装路径一致**：`90-online-upgrade-auto` 用 `-x /usr/bin/online-upgrade`
  判定插件是否存在（上游 `98a966a` 已修），避免刷机首启误判「插件丢失」而下载外部
  `.apk` 覆盖自编二进制；导入脚本按内容幂等校验，并核对 Makefile 安装项、
  守卫判定、预编译落点三处同为该路径。
- **固件完整性校验**：`Package Firmware` 在发布前计算每个固件的 SHA256，以标准
  `sha256sum` 格式写进 Release 正文；上游 `github.rs` 的 `find_sha256_in_text`
  按资产名取到后执行真实比对，不新增任何资产，与「Release 只留固件」一致；

各机型预设对照（`<配置名>` 即 `WRT_CONFIG`，形如 `机型-模组插件`；`<owner>` 为本次编译所用源码仓库 owner）：

| 机型配置 | `tag` | `firmware_pattern` |
| :--- | :--- | :--- |
| `H5000M-qmodem` / `-qmodem-next` / `-modem-pro` | `latest@^<配置名>-<owner>-<分支>-` | `^<配置名>-[0-9]+-sysupgrade\.bin$` |
| `AP3000M-qmodem` / `-qmodem-next` / `-modem-pro` | `latest@^<配置名>-<owner>-<分支>-` | `^<配置名>-[0-9]+-sysupgrade\.bin$` |
| `X86-qmodem` / `-qmodem-next` | `latest@^<配置名>-<owner>-<分支>-` | `^<配置名>-[0-9]+-combined-efi\.img\.gz$` |

说明：

- `tag` 三段锚定 `<配置名>-<owner>-<分支>-`：`H5000M-qmodem` 是
  `H5000M-qmodem-next` 的字符串前缀，只写 `^H5000M-qmodem-` 会让前者命中后者的
  发布；再锚定分支可防止同一 owner 换分支编译时跨分支取最新，分支名中的 `.`
  会转义成 `\.` 再拼进正则；
- X86 的 BIOS/Legacy 机器需把 `firmware_pattern` 改成
  `^<配置名>-[0-9]+-combined\.img\.gz$`（两种镜像分区表不同，不能混用）；
- 上游默认配置里的 `enabled` / `keep_config` 在 v2 的 Rust 与 rpcd 代码中**未被读取**，
  预设不写入这两个键，避免"配了却不起作用"；升级前的配置保留由插件自身逻辑决定；
- `expected_sha256` 不写进预设：那是「本次 Release 的固定值」，出厂固化会让之后
  每个版本都拿旧哈希比对；校验依据改由 Release 正文按资产名提供；
- 上游 `version::pick` 取文本里最后一个点分数字，产物名 `<配置名>-<YYYYMMDD>-...`
  不含点分版本，会回退到 Release 标签并把末尾 `HH.MM.SS` 构建时间当作版本；
  是否升级主要由资产 `updated_at` 判定，版本字段仅用于展示与同版本比较，
  本次按约定未改标签格式。

> [!WARNING]
> **旧固件 OTA 过渡**：产物改用 `机型-模组插件-编译日期` 命名后，旧固件里固化的
> `firmware_pattern` 仍是平台前缀式正则（如
> `^mediatek-filogic-hiveton_h5000m-squashfs-sysupgrade-.*\.bin$`），无法匹配新命名的资产。
> 已刷入旧固件的设备需**手动下载对应 `*-sysupgrade.bin` 刷一次**（X86 用
> `*-combined-efi.img.gz`），或先在 LuCI 里把 `firmware_pattern` 改成上表的新正则，
> 之后即可恢复一键 OTA；新固件出厂预设已是新正则，不受影响。

Rust 后端用**官方 Rust SDK**（rustup stable + `aarch64-unknown-linux-musl` /
`x86_64-unknown-linux-musl`）交叉编译，链接交给 OpenWrt 工具链的交叉 `gcc`，
不经过 OpenWrt SDK 自带的 rust 构建链。MTK 机型显式使用 `-C target-cpu=cortex-a53`
（MT7981 为 Cortex-A53），X86 保持基线指令集；产物为静态 musl ELF，
安装路径与包 Makefile 期望的 `/usr/bin/online-upgrade` 一致。

产物自检（`file`）在两种架构上的措辞不同：`x86_64-unknown-linux-musl` 默认产出
**static-pie linked**（`ET_DYN`，启动时自重定位），`aarch64-unknown-linux-musl` 产出
**statically linked**。两者均无 `PT_INTERP`、无任何 `DT_NEEDED`，同属完全静态，
设备上不需要加载器或共享 libc 即可运行，因此断言同时接受这两种措辞，
只拒绝动态链接、非 ELF64 与错架构产物。在设备上 `file` 看到 `static-pie` 属正常。

两种编译方式的差异（取舍已固定，不做隐式变更）：

| 维度 | 官方 Rust SDK（当前） | OpenWrt SDK 自带 rust |
| :--- | :--- | :--- |
| C 运行库 | `*-unknown-linux-musl` + OpenWrt musl sysroot，静态链接 | 同为 musl 静态链接 |
| rustc 版本 | rustup stable（随官方发布滚动） | 与 SDK 内 rust 版本绑定，通常落后 |
| panic 策略 | 由包内 `Cargo.toml` 固定 `panic = "abort"`，两条路径一致 | 同上 |
| 符号与体积 | profile 固定 `opt-level=z` / `lto` / `codegen-units=1` / `strip` | 同上 |
| 构建耗时 | 约 2~6 分钟（含依赖编译），命中缓存后增量 | 需先构建 buildroot 的 rust/host，小时级 |

因此运行时行为（ABI、静态链接、panic=abort）与原来一致，差异只在 rustc 版本
与构建耗时；不引入 glibc 依赖，也不改变安装路径与文件名。


### 2. 硬件风扇温控与多网切换
- **双温区联动风扇控制 (`luci-app-h5000m-fancontrol`)**：定时轮询 CPU 与模组硬件传感器，通过阶梯 PWM 曲线实现静音与强效散热平衡；
- **多网络智能切换 (`luci-app-h5000m-netmode`)**：支持“纯 5G”、“纯 WAN 有线”及“主备热备 / 负载均衡”三档模式，配合 `mwan3` 探针实现毫秒级容灾切流；
- **AP3000M EEPROM 自动化射频恢复**：开机自启服务 `99-ap3000m-eeprom` 自动提取物理 MAC 并写入 factory 分区，激活 Wi-Fi 6 射频。

---

## 🚀 四、 自动化云编译指南

依托 GitHub Actions 提供全套自动化矩阵编排，无需本地交叉编译环境：

### 工作流矩阵一览

| 工作流文件 | 调度策略 | 核心职责 |
| :--- | :--- | :--- |
| **`WRT-BUILD.yml`** | 手动 `workflow_dispatch` | 自定义按需编译：自选机型与方案（`-qmodem-next` / `-qmodem` / `-modem-pro`），支持 `TEST=true` 快速语法校验 |
| **`MTK-AUTO.yml`** | 每周一定时 05:00 (CST) / 手动 | 自动构建并并行发布 MTK 机型（H5000M / AP3000M）的全部三版本固件 |
| **`OWRT-ALL.yml`** | 每周一定时 05:00 (CST) / 手动 | 自动构建并并行发布 X86 平台的双版本固件 |
| **`Auto-Clean.yml`** | 每日定时 05:00 (CST) / 手动 | 定时仅轮换 30 天以前的 Actions 日志；手动触发可清理 Releases（可选每个机型保留最新一个） |
| **`Cache-Clean.yml`** | 手动（`keep-latest` 默认 / `all` 彻底清空） | 回收 Actions 编译缓存旧条目，每个前缀保留最新一份，避免依赖冲突与冷编译 |

> **CI 配置解耦**：构建矩阵、源码仓库→分支映射、机型/架构/变体元数据统一由
> [`.github/ci-config.json`](./.github/ci-config.json) 提供（`ci_config.py` 生成矩阵与校验），
> 工作流 YAML 只做编排；apt 选源、编译环境初始化、feeds 更新、产物打包、Release/缓存/日志清理
> 全部落在 `.github/scripts/` 下可独立测试的脚本中，并与 `OpenWRT-CI-H5000M` 仓库保持同构。

> **CI 下载策略**：构建期的文件下载统一走 `.github/actions/fluxdown-download`（FluxDown CLI：
> Range 探测分段、不支持时降为单连接、失败自动重试并校验尺寸/摘要）；`curl` 仅用于探测
> （HEAD / Range / 清单）与安装 FluxDown CLI 本身。

> 所有作业统一运行在 `ubuntu-26.04`。`ubuntu-latest` 自 2026-10-19 起滚动迁移到
> Ubuntu 26.04（迁移期内仍可能落到 24.04），因此显式锁定标签。上游
> `init_build_environment.sh` 仅识别到 `noble`，初始化步骤会注入兼容补丁把脚本内
> 代号映射为 `noble`，复用已验证的 GCC 13 / LLVM 23 工具链参数集，避免
> `Unsupported OS` 直接退出。

### 手动构建步骤指引

1. 登录 GitHub，进入仓库 **Actions** 页面；
2. 在左侧工作流列表选择 **`WRT-BUILD`**，点击右侧 **`Run workflow`**；
3. 选择目标机型配置（例如 `H5000M-qmodem-next`、`H5000M-qmodem` 或 `H5000M-modem-pro`）；
4. 源码仓库由流水线自动识别绑定，无需手动输入；
5. 如需输出正式固件，将 **`TEST`** 参数改为 **`false`** 即可。

---

## 📂 仓库项目结构

```text
H5000M-CI-Qmodem/
├── .github/ci-config.json      # CI 唯一配置源：矩阵 / 源码分支映射 / 机型元数据 / 默认时区与 NTP
├── .github/scripts/            # CI 可复用脚本（与 OpenWRT-CI-H5000M 同构）
│   ├── ci_config.py            # 读取 ci-config.json：生成 matrix / 解析构建目标
│   ├── load-defaults.sh        # 严格加载 Config/OWRT-DEFAULT.txt（白名单键）
│   ├── setup-build-env.sh      # 清盘 / apt 换源 / 依赖 / init 脚本 / 北京时间时区
│   ├── select-apt-mirror.sh    # 按持续吞吐选择 apt 镜像
│   ├── patch-init-env.py       # 上游 init_build_environment.sh 代号兼容补丁
│   ├── update-feeds.sh         # feeds 更新与上游补丁 workaround
│   ├── package-firmware.sh     # 产物挑选 / 重命名 / SHA256 表
│   ├── clean-old-releases.sh   # Release 分组清理（WRT-CORE 与 Auto-Clean 共用）
│   ├── clean-workflow-runs.sh  # 30 天前 Actions 运行记录清理
│   └── cache-clean.sh          # Actions 缓存清理（keep-latest / all）
├── .github/workflows/          # GitHub Actions 云编译流水线（薄编排）
│   ├── WRT-CORE.yml            # 核心编译执行引擎
│   ├── WRT-BUILD.yml           # 手动触发定制编译
│   ├── MTK-AUTO.yml            # MTK 架构定时自动发版
│   ├── OWRT-ALL.yml            # X86 架构定时自动发版
│   ├── Auto-Clean.yml          # 日志轮换与手动 Release 清理
│   └── Cache-Clean.yml         # 构建缓存回收
├── .github/actions/fluxdown-download/action.yml  # FluxDown 大文件下载 composite action
├── AP3000M-EEPROM/             # AP3000M 射频恢复专属资产与脚本
├── Config/                     # 模块化 Kconfig 配置文件片段
│   ├── OWRT-DEFAULT.txt        # 集中化出厂默认网络与无线参数
│   ├── GENERAL.txt             # 通用内核优化与基础插件
│   ├── QMODEM-NEXT.txt         # QModem Next 现代化前端依赖
│   ├── QMODEM.txt              # 传统 QModem 前端依赖
│   ├── MODEM-PRO.txt           # Modem Pro 统一方案依赖（禁用 QModem）
│   ├── H5000M-*.txt            # H5000M 各方案目标配置
│   ├── AP3000M-*.txt           # AP3000M 各方案目标配置
│   └── X86-*.txt               # X86 各方案目标配置
├── Scripts/                    # 流水线生命周期钩子脚本
│   ├── Packages.sh             # 第三方 Feed 扩展源同步与锁定
│   ├── Packages-OnlineUpgrade.sh  # 在线升级插件导入（结构断言 + 行尾归一化）
│   ├── OnlineUpgradePreset.sh  # 按机型生成 /etc/config/online-upgrade
│   ├── Handles.sh              # 补丁修补、静态资源预置与依赖注入
│   ├── patch-system-defaults.py # 注入默认时区（北京时间）与三台 NTP，删除其它 NTP
│   └── Settings.sh             # 出厂默认 IP、Wi-Fi 与参数配置
├── index.html                  # 现代化固件发布聚合展示落地页
└── README.md                   # 固件说明文档
```

---

## 💖 致敬与鸣谢

* 🐧 **底包源码**：[immortalwrt/immortalwrt](https://github.com/immortalwrt/immortalwrt)（主线路由基石）· [VIKINGYFY/immortalwrt](https://github.com/VIKINGYFY/immortalwrt)（板级专属适配源码）
* 👤 **编译框架**：[VIKINGYFY/OpenWRT-CI](https://github.com/VIKINGYFY/OpenWRT-CI)（优秀的开源自动化云编译框架）
* 👤 **蜂窝模组与 CPE 套件**：
  - [FUjr/QModem](https://github.com/FUjr/QModem)（强大的蜂窝模组管理套件与 Next 前端生态）
  - [FAN789](https://github.com/FAN789)（H5000M 硬件风扇温控与网络模式切换套件原作者）
  - [LianXia233](https://github.com/LianXia233)（[modem-pro-unified](https://github.com/LianXia233/modem-pro-unified) 统一模组管理方案、通用解耦管理界面与在线 OTA 升级套件）

---

> 📜 **许可协议**：本项目基于 [GNU General Public License v3.0 (GPL-3.0)](LICENSE) 协议发布。
