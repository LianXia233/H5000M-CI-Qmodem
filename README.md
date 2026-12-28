<a id="top"></a>
<div align="center">

<img src="docs/assets/readme-banner.svg" width="100%" alt="H5000M-CI-Qmodem 云编译矩阵">

[![](https://img.shields.io/github/actions/workflow/status/LianXia233/H5000M-CI-Qmodem/MTK-AUTO.yml?branch=main&label=MTK-AUTO&color=6366F1)](https://github.com/LianXia233/H5000M-CI-Qmodem/actions/workflows/MTK-AUTO.yml) [![](https://img.shields.io/github/actions/workflow/status/LianXia233/H5000M-CI-Qmodem/OWRT-ALL.yml?branch=main&label=OWRT-ALL&color=8B5CF6)](https://github.com/LianXia233/H5000M-CI-Qmodem/actions/workflows/OWRT-ALL.yml) [![](https://img.shields.io/badge/%E6%A8%A1%E7%BB%84%E6%96%B9%E6%A1%88-3%20%E7%A7%8D%E8%B7%AF%E7%BA%BF-6366F1)](#stacks) <br/>
[![](https://img.shields.io/badge/ImmortalWrt-master%20%2F%20owrt%20%2F%2025.12-blueviolet)](#sources) [![](https://img.shields.io/github/license/LianXia233/H5000M-CI-Qmodem?color=22C55E)](LICENSE) [![](https://img.shields.io/github/stars/LianXia233/H5000M-CI-Qmodem?style=flat&color=F59E0B)](https://github.com/LianXia233/H5000M-CI-Qmodem/stargazers)

**基于 ImmortalWrt 的云编译固件矩阵：Hiveton H5000M · AirPi AP3000M · x86_64 × 三种模组管理路线**

[📥 **GitHub Releases**](https://github.com/LianXia233/H5000M-CI-Qmodem/releases) · [🌐 **在线固件门户**](https://lianxia233.github.io/H5000M-CI-Qmodem/) · [⚙️ **Actions 构建中心**](https://github.com/LianXia233/H5000M-CI-Qmodem/actions) · [📋 **更新日志**](CHANGELOG.md)

[核心亮点](#overview) · [构建矩阵](#matrix) · [模组方案](#stacks) · [刷机指南](#quickstart) · [在线升级](#ota) · [工作流](#workflows) · [出厂默认](#defaults) · [二次定制](#customize) · [常见问题](#faq)

</div>

---

## <a id="overview"></a>✨ 核心亮点

- **多平台 × 多方案矩阵**：8 个独立编译配置覆盖 5G CPE 旗舰 **Hiveton H5000M**（MT7987A，Wi-Fi 7）、高性价比 **AirPi AP3000M**（MT7981B，Wi-Fi 6）与通用 **x86_64** 软路由，每款硬件提供不同组合的蜂窝模组管理栈。
- **配置与编排彻底解耦**：`.github/ci-config.json` 是唯一配置源，集中声明源码分支映射、机型架构、默认源码与源码白名单；工作流 YAML 只负责触发与调用。
- **模组栈源头隔离**：`qmodem-next` / `qmodem` 走本地 QModem `src-link` feed；`modem-pro` 独立引入 `modem-pro-unified` 单包并跳过 QModem 克隆与 feed 注册，避免依赖链串包。
- **编译与打包提速**：宿主 rustup 直编 Rust 后端（`modemd` 开启 `MODEM_PRO_HOST_RUST=1` 免编 OpenWrt `rust/host`；AP3000M 风扇守护进程预编译；`online-upgrade` 官方 Rust SDK 交叉编译），配合工具链 / ccache / `dl` 多级缓存。
- **安全发布与回滚保障**：先发布成功再按分组清理旧 Release（编译失败历史固件原样保留）；`SHA256` 直接写入 Release 正文，配合内置 `luci-app-online-upgrade` v2.7 规则实现一键 OTA。
- **友好开箱体验**：默认 **Vantage** 主题（同时预装 Aurora 主题）、`OWRT` Wi-Fi、完整网络热备（`luci-app-h5000m-netmode`）、HomeProxy、EasyTier 与中文 TTYD Web 终端。

---

## <a id="matrix"></a>🖥️ 硬件与构建矩阵

### <a id="sources"></a>源码仓库与分支映射

源码 → 分支的绑定由 `ci-config.json` 中的 `sources` 维护，手动构建只需选源码仓库，分支自动匹配，无需手填分支名：

| 源码仓库 | 分支 | 说明 |
| :--- | :--- | :--- |
| [`immortalwrt/immortalwrt`](https://github.com/immortalwrt/immortalwrt) | `master` | ImmortalWrt 官方主线，绝大多数配置的默认源码 |
| [`VIKINGYFY/immortalwrt`](https://github.com/VIKINGYFY/immortalwrt) | `owrt` | VIKINGYFY 定制主线，`modem-pro` 定时构建默认源码 |
| [`chasey-dev/immortalwrt-mt798x-rebase`](https://github.com/chasey-dev/immortalwrt-mt798x-rebase) | `25.12` | MTK Filogic 重定基线分支，H5000M / AP3000M 手动构建可选 |

### 8 个编译配置一览

| `CONFIG`（配置名 / 固件前缀） | 硬件平台 | 模组管理路线 | 定时默认源码 | 手动可选源码 | 定时工作流 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `H5000M-qmodem-next` | Hiveton H5000M · Wi-Fi 7 | QModem Next | `immortalwrt/master` | 3 个源码均可 | `MTK-AUTO` |
| `H5000M-qmodem` | Hiveton H5000M · Wi-Fi 7 | 经典 QModem | `immortalwrt/master` | 3 个源码均可 | `MTK-AUTO` |
| `H5000M-modem-pro` | Hiveton H5000M · Wi-Fi 7 | Modem Pro | `VIKINGYFY/owrt` | 3 个源码均可 | `MTK-AUTO` |
| `AP3000M-qmodem-next` | AirPi AP3000M · Wi-Fi 6 | QModem Next | `immortalwrt/master` | 3 个源码均可 | `MTK-AUTO` |
| `AP3000M-qmodem` | AirPi AP3000M · Wi-Fi 6 | 经典 QModem | `immortalwrt/master` | 3 个源码均可 | `MTK-AUTO` |
| `AP3000M-modem-pro` | AirPi AP3000M · Wi-Fi 6 | Modem Pro | `VIKINGYFY/owrt` | 3 个源码均可 | `MTK-AUTO` |
| `X86-qmodem-next` | 通用 x86_64 · UEFI/BIOS | QModem Next | `immortalwrt/master` | 固定 `immortalwrt/master`（`pin_source`） | `OWRT-ALL` |
| `X86-qmodem` | 通用 x86_64 · UEFI/BIOS | 经典 QModem | `immortalwrt/master` | 固定 `immortalwrt/master`（`pin_source`） | `OWRT-ALL` |

> [!NOTE]
> - **定时与手动的源码默认值不同**：定时任务（`MTK-AUTO`）按各配置默认源码构建 6 个 MTK 目标；手动 `WRT-BUILD` 的 `SOURCE` 下拉默认选中 `immortalwrt/immortalwrt`。手动编译 `*-modem-pro` 若希望沿用 `owrt` 分支，请在下拉里选择 `VIKINGYFY/immortalwrt`（其他允许源码同样受支持）。
> - **X86 锁定源码**：两个 `X86-*` 配置声明了 `pin_source: true`。手动触发若误选其他源码，`ci_config.py` 不会报错中断，而是输出 `::warning` 并自动强制改回 `immortalwrt/immortalwrt`；X86 不提供 `modem-pro` 配置。

---

## <a id="stacks"></a>📡 三种模组管理方案对比

| 对比维度 | QModem Next | 经典 QModem | Modem Pro（统一版） |
| :--- | :--- | :--- | :--- |
| 配置后缀 | `*-qmodem-next` | `*-qmodem` | `*-modem-pro`（仅 H5000M / AP3000M） |
| LuCI 主包 | `luci-app-qmodem-next` | `luci-app-qmodem` + `luci-i18n-qmodem-zh-cn` | `modem-pro`（单一融合包） |
| 界面形态 | 现代响应式 JS 前端 | 经典 LuCI 表单界面 | ucode / JS 界面（移动网络 → 5G 终端） |
| 后端与协议 | QModem 核心 + `ubus-at-daemon` / QMI 驱动 | QModem 核心（含移远定制 `quectel-CM-5G-M` 选项） | Rust 守护进程 `modemd`，原生接管 QMI / MBIM 并经 netifd 纳管 |
| 短信组件 | `sms-forwarder-next` 短信转发中心 | `sms-tool` / `sms-tool_q` | `modemd` 内置管理（不依赖 QModem 短信栈） |
| 叠加配置片段 | `Config/QMODEM-NEXT.txt` | `Config/QMODEM.txt` | `Config/MODEM-PRO.txt` |
| 默认源码（定时） | `immortalwrt/master` | `immortalwrt/master` | `VIKINGYFY/owrt` |
| 包源隔离 | 克隆 [`FUjr/QModem`](https://github.com/FUjr/QModem) 并注册本地 feed | 同左 | **完全跳过** QModem 克隆与 feed 注册；改从 [`LianXia233/modem-pro-unified`](https://github.com/LianXia233/modem-pro-unified) 生成独立 feed |

- **Modem Pro 的 Rust 直编加速**：构建环境变量注入 `MODEM_PRO_HOST_RUST=1` / `CONFIG_MODEM_PRO_HOST_RUST=y`，由 Runner 宿主 rustup 直接编译 `modemd`，避免 OpenWrt 从源码构建整套 Rust 工具链（节省 1.5～3 小时量级的工具链开销）。`Scripts/Packages.sh` 同时向包 Makefile 注入 `MODEM_PRO_RUSTUP_HOOK` 并把 `Scripts/modem-pro-rustup-build.sh` 复制进包目录：宏只传 make 变量参数调用该独立脚本（避免 buildroot 多层 make 展开吞掉宏内 `$$` shell 变量），由脚本用 `rustup which` 显式解析配套的真实 `cargo`/`rustc`、按 host 三元组定位 `rust-lld` 绝对路径、用 `$(TARGET_CC_NOCACHE)` 编译 `ring` C 代码，从而隔离 `staging_dir/host/bin` 中 buildroot 自带 Rust（仅含宿主 std）对裸 `cargo` 的劫持；编译前还有秒级 `rust-lld` 交叉冒烟自检。`MODEM-PRO.txt` 同时将 `qmodem`、`luci-app-qmodem*`、`sms-tool*`、`ubus-at-daemon`、`sms-forwarder-next` 等全部显式设为 `n` 并追加配置自检。
- **通用核心配置**：`Config/GENERAL.txt` 默认带入 HomeProxy、网络模式热备（`luci-app-h5000m-netmode`）、EasyTier、迷你磁盘管理、Samba4、自动重启、TTYD 与 `luci-app-online-upgrade`，并显式关闭原生的 `luci-app-attendedsysupgrade`。
- **风扇散热配套**：
  - **H5000M**：`Config/H5000M-*.txt` 启用 `luci-app-h5000m-fancontrol` 双温感风扇调速，搭配 `kmod-cryptodev`、`kmod-tls` 硬件加速模块。
  - **AP3000M**：三个变体均启用 `luci-app-airpi-fancontrol`；CI 用 Runner rustup 官方 musl target + `rust-lld` 自包含静态预编译零依赖 Rust 守护进程 `airpi-fanctl`（不再调用会连带编译 `tools/rust` 的 `make toolchain/install`），`Packages.sh` 为包内已不存在的 `rust-package.mk` / `rust/host` 引用添加文件存在守卫，防止 `lang/rust` 从上游 feed 移除后包被扫描阶段静默丢弃；若预编译异常仍保留回退清理逻辑（注意上游 feed 已移除 `lang/rust` 时源码回退不可用，需看预编译报错）。

---

## <a id="quickstart"></a>🚀 下载与刷机指南

### 1. 认准产物文件名（v2.7 命名规则）

所有可直接刷写的完整固件统一命名为：

```text
<WRT_CONFIG>-<WRT_ARCH>-<YY.MM.DD>-<镜像类型>.<扩展名>
```

- **架构段**：H5000M / AP3000M 为 `aarch64`，x86 为 `x86-64`（注意 x86 段含连字符，如 `X86-qmodem-next-x86-64-...`）。
- **日期段**：北京时间点分日期 `YY.MM.DD`（如 `26.12.21`）。
- **白名单过滤**：仅保留 `sysupgrade` / `factory` / `combined` / `combined-efi` / `image` / `image-efi` 类型；`buildinfo`、`manifest`、内核散件、`sha256sums` 等一律剔除。
- **真实资产示例**（已对照 Releases 实测）：
  - `H5000M-qmodem-next-aarch64-26.12.21-sysupgrade.bin`
  - `H5000M-modem-pro-aarch64-26.12.21-sysupgrade.bin`
  - `AP3000M-qmodem-aarch64-26.12.21-sysupgrade.bin`

### 2. 校验 SHA256

仓库**不单独上传 `.sha256` 文件**，而是把标准 `sha256sum` 表格写入每个 Release 正文的代码块。下载后可在本地核对：

```bash
# Linux：将 Release 正文代码块里的两行保存为 SHA256SUMS 后执行
sha256sum -c SHA256SUMS

# 或直接对单文件手工比对
sha256sum H5000M-qmodem-next-aarch64-26.12.21-sysupgrade.bin
```

### 3. 各平台刷写建议

| 平台 | 推荐文件 | 刷写方式与注意事项 |
| :--- | :--- | :--- |
| **Hiveton H5000M** | `H5000M-<变体>-aarch64-<YY.MM.DD>-sysupgrade.bin` | 原 OpenWrt/ImmortalWrt 系统用「系统 → 备份与升级」刷入；救砖可用 U-Boot Web 恢复页。跨模组方案切换建议**不保留配置**（刷机后重新配置拨号与网络）。 |
| **AirPi AP3000M** | `AP3000M-<变体>-aarch64-<YY.MM.DD>-sysupgrade.bin` | 同上；跨源码家族刷机后若后台打不开或不能上网，优先检查下文 **LAN/WAN 网口映射**。 |
| **x86_64（UEFI）** | `X86-<变体>-x86-64-<YY.MM.DD>-combined-efi.img.gz` | 解压后用 `dd` / balenaEtcher / Rufus 写入磁盘（在线 OTA 也默认匹配此文件）。 |
| **x86_64（Legacy BIOS）** | `X86-<变体>-x86-64-<YY.MM.DD>-combined.img.gz` | **Legacy BIOS 机型必须使用 `combined`，切勿使用 `combined-efi`**，二者分区表与引导方式不同。 |
| **虚拟机 / 安装介质** | `*-combined.vmdk`（VMware）/ `*-image-efi.iso`（UEFI ISO）/ `*-image.iso`（Legacy ISO） | 每个 X86 Release 一次产出 6 个镜像格式；`image*.iso` 适合挂载安装，`vmdk` 可直接导入虚拟机。 |

> [!WARNING]
> **AP3000M 的 LAN / WAN 网口映射随源码而变**
> 基于 `immortalwrt/immortalwrt` 与 `VIKINGYFY/immortalwrt` 两套源码编译出的 AP3000M 固件，板级 LAN/WAN 口定义相反。若互刷后打不开后台或无法上网，**先把网线交换插到另一个网口试试**，再登录后台「网络 → 接口」核对。

<details>
<summary><strong>🔧 展开查看：AP3000M 开机 EEPROM 自动修复机制</strong></summary>

仓库内置 `AP3000M-EEPROM/` 模板与脚本，由 `Scripts/Handles.sh` 在 `WRT_CONFIG` 含 `AP3000M` 时注入 OpenWrt overlay 目录（`files/lib/firmware/mediatek/mt7981_eeprom_mt7976_dbdc.bin` 与 `files/etc/uci-defaults/99-ap3000m-eeprom`），随首次开机自动执行一次（成功后由 OpenWrt 自动移除该 uci-defaults 脚本）：

1. **双重守卫**：仅当块设备 `/dev/mmcblk0p2` 与固件内 EEPROM 模板同时存在时才执行；读取 eMMC factory 分区**前 4 字节**，若等于芯片标识 `81 79 00 00` 说明出厂 EEPROM 已初始化，直接跳过（非全零但芯片标识缺失的异常分区才会进入写入流程）。
2. **设备 MAC 派生**：优先读取 `eth0` MAC，缺失则回退 `lan1` MAC，再缺失兜底 `00:00:00:00:00:01`；将基础 MAC 写入模板**偏移 4**，将基础 MAC **末 3 字节 +1（满 255 自动向高位进位）** 写入**偏移 10** 作为第二射频口 MAC。
3. **写入与冗余备份**：写入前先校验内存副本头部芯片标识 `81 79 00 00`，通过后以 `bs=4096 count=1 conv=notrunc` 写入 `/dev/mmcblk0p2`，并同步回写 `$TPL` 固件文件保证 mt76 加载路径一致；失败会非零退出且中止写入。
4. **5G 无线修正**：自动把 `radio1`（MT7976 DBDC 的 5G 射频口）设为 `band='5g'`、`channel='36'` 并 reload 无线；`htmode` 默认 `HE160`，且 `Handles.sh` 在构建时会按 `OWRT-DEFAULT.txt` 的 `WIFI_5G_WIDTH` 自动替换（如频宽设为 `80` 则写为 `HE80`）。

</details>

---

## <a id="ota"></a>🔄 在线升级（OTA）规则说明

固件内置 [`luci-app-online-upgrade`](https://github.com/LianXia233/luci-app-online-upgrade)（Rust 后端），出厂预设由 `Scripts/OnlineUpgradePreset.sh` 在构建期按本次真实编译变量动态生成（写入 `/etc/config/online-upgrade`），并附带 `/etc/online-upgrade/firmware-version` 版本标记文件。

### v2.7 核心规则：`tag` 与 `tag_rule` 解耦

- **`option tag 'latest'`**：追踪模式固定为 `latest`（筛选最新发布批次），**不再使用旧版的 `latest@正则` 写法**。
- **`option tag_rule '<正则>'`**：单独声明 Release 标签过滤正则。Tag 格式为 `<WRT_CONFIG>-<owner>-<分支>-<YY.MM.DD-HH.MM.SS>`，`tag_rule` 锚定到「完整配置名 + 源码 owner + 分支」三级前缀：
  - 防止字符串前缀碰撞：`H5000M-qmodem` 绝不会误匹配 `H5000M-qmodem-next`。
  - 防止跨分支误升：同一配置若分别用 `master` 与 `owrt` 编译，升级流只跟随你当前固件所对应的那条源码分支线。
  - 分支名中的 `.` 会自动转义为 `\.`。
- **`option firmware_pattern '<正则>'`**：锚定 `<配置>-<架构>-<点分日期>-sysupgrade.bin`（X86 默认匹配 `combined-efi.img.gz`），并提供架构信息供插件兼容性判定。脚本生成后还会用 `26.11.09` 示例资产名与示例 Tag 自检两条正则，匹配不过直接终止构建。

### 常见配置的实际生成值（示例）

| 构建目标（以各自默认源码为例） | `tag_rule` | `firmware_pattern` |
| :--- | :--- | :--- |
| `H5000M-qmodem-next`（`immortalwrt/master`） | `^H5000M-qmodem-next-immortalwrt-master-` | `^H5000M-qmodem-next-aarch64-[0-9.]+-sysupgrade\.bin$` |
| `H5000M-qmodem`（`immortalwrt/master`） | `^H5000M-qmodem-immortalwrt-master-` | `^H5000M-qmodem-aarch64-[0-9.]+-sysupgrade\.bin$` |
| `H5000M-modem-pro`（`VIKINGYFY/owrt`） | `^H5000M-modem-pro-VIKINGYFY-owrt-` | `^H5000M-modem-pro-aarch64-[0-9.]+-sysupgrade\.bin$` |
| `X86-qmodem-next`（`immortalwrt/master`） | `^X86-qmodem-next-immortalwrt-master-` | `^X86-qmodem-next-x86-64-[0-9.]+-combined-efi\.img\.gz$` |

> 手动选择其他源码构建时，`tag_rule` 中的 `<owner>-<分支>` 会自动替换为所选源码的实际 owner 与分支（如 `chasey-dev` / `25.12`），与本次 Release Tag 严格对齐。

<details>
<summary><strong>📄 展开查看：全部 11 个 UCI 预设项与版本标记文件</strong></summary>

生成文件 `/etc/config/online-upgrade` 共写入 **11 个 `option`**（已剔除上游当前代码不读取的 `enabled` / `keep_config` / `last_upgrade_version`）：

| UCI 键 | 默认值 | 作用 |
| :--- | :--- | :--- |
| `repo` | `LianXia233/H5000M-CI-Qmodem`（可用 `ONLINE_UPGRADE_SOURCE_REPO` 覆盖） | 固件升级源仓库 |
| `tag` | `latest` | 追踪最新发布批次 |
| `tag_rule` | `^<WRT_CONFIG>-<WRT_INFO>-<转义后分支>-` | 限定 Tag 归属配置与源码分支 |
| `firmware_pattern` | 见上表正则 | 精确匹配可刷写主固件 |
| `min_size_mb` | `15` | 最小合法固件体积保护（MB） |
| `proxy` | `https://gh.acg2.mom/` | GitHub 下载加速前缀（可在 LuCI 修改） |
| `expected_sha256` | `''`（留空） | 留空时自动读取 Release 正文中的 `sha256sum` 表 |
| `dl_workers` / `dl_chunk_mb` | `6` / `4` | 多线程并发下载线程数与分块大小（MB） |
| `dl_stall_sec` / `dl_retries` | `30` / `3` | 下载停滞超时秒数与失败重试次数 |

版本标记文件 `/etc/online-upgrade/firmware-version` 采用 `KEY='VALUE'` 结构：

- `DEVICE`：本仓库取值为 `<WRT_CONFIG>`（如 `H5000M-qmodem-next`）
- `ARCH`：目标架构（`aarch64` 或 `x86-64`）
- `VERSION`：与产物同源的 `YY.MM.DD` 点分日期（插件优先读取此字段做版本比较）
- `BUILD_TIME`：精确到秒的编译时间（带 `+08:00` 时区）
- `BUILD_SEQ`：`seq-<GitHub Run ID>`，全局单调递增且重跑不变

</details>

> [!IMPORTANT]
> **旧版本固件首次升级过渡提示**
> 早期固件内固化的是旧版 `firmware_pattern`（如平台前缀式 `^mediatek-filogic-...-squashfs-sysupgrade-.*\.bin$`）以及 `tag = latest@...` 旧写法，无法匹配当前带架构段与点分日期的资产名。从旧固件升级到当前版本，可任选其一：
> 1. **手动刷一次**最新的 `*-sysupgrade.bin`（X86 用 `*-combined-efi.img.gz`），此后即可在「系统 → 在线升级」一键直升；
> 2. **SSH 在线改配置（免手动下载刷机）**，以 `H5000M-qmodem-next`（官方 master）为例：
>    ```sh
>    uci set online-upgrade.settings.tag='latest'
>    uci set online-upgrade.settings.tag_rule='^H5000M-qmodem-next-immortalwrt-master-'
>    uci set online-upgrade.settings.firmware_pattern='^H5000M-qmodem-next-aarch64-[0-9.]+-sysupgrade\.bin$'
>    uci commit online-upgrade
>    ```
>    然后在 LuCI 的在线升级页面重新检查更新即可（其他变体按上表替换正则前缀）。

---

## <a id="workflows"></a>⚙️ 工作流与自动化调度

所有定时任务 cron 均按 UTC 书写，下表已统一换算为**北京时间（UTC+8）**：

| 工作流 | 触发条件（北京时间） | 输入参数与默认值 | 职责与行为 |
| :--- | :--- | :--- | :--- |
| `MTK-AUTO.yml` | **每周一 05:00**（`0 21 * * 0`）+ 手动 | `PACKAGE`（多行追加）、`TEST`（默认 `false`） | 读取 `ci-config.json` 中 `workflow: MTK-AUTO` 的 6 个配置（H5000M / AP3000M × 3 方案），按各自默认源码并行编译（`fail-fast: false`） |
| `OWRT-ALL.yml` | **每周一 05:00**（`0 21 * * 0`）+ 手动 | `PACKAGE`、`TEST`（默认 `false`） | 构建 `X86-qmodem-next` 与 `X86-qmodem` 两个 x86_64 目标 |
| `WRT-BUILD.yml` | 仅手动 | `CONFIG`（8 选 1，默认 `H5000M-qmodem-next`）、`SOURCE`（默认 `immortalwrt/immortalwrt`）、`PACKAGE`、`TEST`（默认 `false`） | `resolve` 作业先调用 `ci_config.py resolve` 校验源码并推导分支/架构，再调用 `WRT-CORE` 编译单个目标 |
| `WRT-CORE.yml` | **仅 `workflow_call`**（被上述工作流调用，不能单独手动运行） | `WRT_CONFIG` 等完整编译参数 | 执行初始化、Feeds、包克隆、预编译、OpenWrt 编译、打包、发布与发布后清理的完整流水线 |
| `Auto-Clean.yml` | **每天 05:00**（`0 21 * * *`）+ 手动 | `clean_releases`（默认 `true`）、`keep_latest_per_device`（默认 `false`） | **定时任务只清理 30 天前的 Actions 运行记录**，不动 Releases；Release 清理仅在手动触发且勾选 `clean_releases` 时执行 |
| `Cache-Clean.yml` | **仅手动**（无定时 cron） | `mode`：`keep-latest`（默认）/ `all` | 清理构建缓存：`keep-latest` 每个前缀保留最新一份，`all` 彻底清空 |

> [!CAUTION]
> **手动运行 `Auto-Clean` 极易清空全部历史固件，请务必先看这里！**
> 手动触发 `Auto-Clean` 的界面默认值是 `clean_releases = true` 且 `keep_latest_per_device = false`。直接点击「Run workflow」会调用 `clean-old-releases.sh --all`，**删除全部非草稿 Release 并连带删除远端 Tag**！
> - 只想清理运行日志：手动触发时取消勾选 `clean_releases`。
> - 想精简旧固件：保持 `clean_releases` 勾选，并**务必勾选** `keep_latest_per_device`（调用 `--keep-latest`，按 Tag 去掉末尾 `-YY.MM.DD-HH.MM.SS` 后的前缀分组，每组保留最新一个）。
> - 日常定时构建无需担心此风险：固件发布成功后，流水线仅按「`WRT_CONFIG` + `WRT_INFO` + `WRT_BRANCH`」前缀清理同组旧版本（保留本次 Tag），清理失败也不会把已成功的编译标红（`continue-on-error: true`）。

<details>
<summary><strong>🧱 展开查看：单次构建内部执行顺序与缓存策略</strong></summary>

1. **Runner 环境**：`ubuntu-26.04`。上游 ImmortalWrt 的 `init_build_environment.sh` 包列表仅识别 `noble`（Ubuntu 24.04），仓库用 `.github/scripts/patch-init-env.py` 兼容适配；同时预装宿主 Rust `rustup` 与基础构建依赖。
2. **加速下载与工具链**：源码包下载走 `.github/actions/fluxdown-download`（FluxDown CLI 多线程加速）；通过 `select-apt-mirror.sh` 优选 APT 镜像，`setup-build-env.sh` 完成依赖准备。
3. **多级缓存**：使用 `actions/cache/restore@v6` + `save@v6` 分别缓存工具链/`ccache`（key 绑定目标平台+源码+分支，支持前缀回退）与 `dl` 下载目录（按源码+分支共享，多机型共用）。失败任务也会保存缓存，避免「超时 → 无缓存 → 再超时」死循环。
4. **包与 Feeds 准备**：`Packages-OnlineUpgrade.sh` 将在线升级包克隆整理进 `package/`；`Packages.sh` 拉取主题（Vantage/Aurora/Argon 等）与插件源，非 Modem Pro 变体将 QModem 注册为本地 `src-link` feed 并做 APK 版本号合法化清洗，Modem Pro 注册独立 feed 并注入 `MODEM_PRO_RUSTUP_HOOK`、复制 `modem-pro-rustup-build.sh` 到包目录（隔离 `staging_dir/host/bin` 的 `cargo` 且规避宏内 `$$` 多层展开），AP3000M 风扇包注入 `rust-package.mk` 缺失守卫。
5. **配置合并与断言**：机型 `.txt` + `GENERAL.txt` + 方案 `.txt` 合并 → `Settings.sh`（无线、主题种子、NTP、OTA 预设与版本标记）→ `make defconfig` → `check_defconfig.py` 逐符号核对 `.config.requested`，防止关键包被 Kconfig 静默丢弃；同时校验目标设备符号与固件版本标记 `VERSION == WRT_DATE_DOT`。
6. **预编译与正式编译**：AP3000M 风扇用 rustup `rust-lld` 预编译、Modem Pro 先做 `rust-lld` 冒烟自检再在包内以绑定的 rustup `cargo`/`rustc`/`rust-lld` 直编 `modemd`、`online-upgrade` 官方 Rust SDK 交叉编译（链接器取 OpenWrt 交叉工具链，`opt-level=z`/`lto`/`strip`），随后执行 OpenWrt `make -j` 编译。
7. **发布**：`package-firmware.sh` 筛选白名单镜像并改写标准文件名，计算 SHA256 表注入 `WRT_SHA256_TABLE`，由 `softprops/action-gh-release@v3`（Node 24 原生）上传资产并写入 Release 正文。

</details>

---

## <a id="defaults"></a>🎛️ 出厂默认参数

参数统一来源于 `Config/OWRT-DEFAULT.txt`（由 `.github/scripts/load-defaults.sh` 白名单加载）与 `Scripts/Settings.sh`：

| 项目 | 默认值 | 备注 |
| :--- | :--- | :--- |
| LAN IP | `192.168.10.1` | 子网掩码 `255.255.255.0` |
| 后台账号 / 密码 | `root` / **无密码** | 登录后建议立即设置强密码 |
| 默认主机名 | `OWRT` | 可在 `OWRT-DEFAULT.txt` 改 `WRT_NAME` |
| 默认主题 | **Vantage**（另预装 Aurora 主题） | `Settings.sh` 写入 `luci.main.theme_seeded` 种子，升级配置时不覆盖用户后续手动切换的主题 |
| Wi-Fi SSID / 密码 | `OWRT` / `12345678` | WPA/WPA2 混合加密（`psk-mixed`），国家码 `CN` |
| Wi-Fi 频宽与世代 | H5000M：Wi-Fi 7（`EHT40` / `EHT160`）<br>AP3000M：`HE40` / `HE160` | 2.4G 默认 40MHz、5G 默认 160MHz；AP3000M 首次 EEPROM 初始化会将 radio1 设为信道 36，频宽按 `WIFI_5G_WIDTH` 同步（默认 `HE160`） |
| 时区 | `CST-8`（`Asia/Shanghai`） | 由 `ci-config.json` 的 `settings` 与 `OWRT-DEFAULT.txt` 保持一致 |
| 默认 NTP 服务器 | `ntp.tencent.com`、`time.cloudflare.com`、`ntp.aliyun.com` | 构建期改写 `config_generate` 并清理 DHCP 下发与上游默认 NTP，仅保留这三台 |

---

## <a id="customize"></a>🛠️ 二次定制与 Fork 构建

### 最快自定义路径

1. **Fork 仓库并启用 Actions**：GitHub Fork 默认关闭工作流，请先在 `Actions` 页点击启用。工作流自身已声明 `permissions: contents: write, actions: write`，使用仓库内置 `GITHUB_TOKEN` 即可发布 Release，**无需额外配置 PAT Secret**。
2. **改出厂参数**：编辑 `Config/OWRT-DEFAULT.txt`（IP、主机名、SSID、Wi-Fi 密码、主题、NTP、时区），或改 `ci-config.json` 中的 `settings`。
3. **临时追加插件**：在 `WRT-BUILD` / `MTK-AUTO` 手动触发表单的 `PACKAGE` 框按行填入包名，例如：
   ```text
   CONFIG_PACKAGE_luci-app-openclash=y
   CONFIG_PACKAGE_luci-app-mosdns=y
   ```
   （`Packages.sh` 已预置 OpenClash、PassWall/PassWall2、Nikki/Momo、MosDNS、OpenList2 等常用仓库的拉取，追加对应 `CONFIG_PACKAGE_*` 即可选中；`TEST=true` 仅生成 `.config` 不编译固件。）
4. **调整长期插件集**：公共插件改 `Config/GENERAL.txt`；特定机型插件改对应的 `Config/<WRT_CONFIG>.txt`；特定模组栈互斥项改 `QMODEM-NEXT.txt` / `QMODEM.txt` / `MODEM-PRO.txt`。
5. **源码全包适配细节**：注意 `VIKINGYFY/immortalwrt` 源码用 `fullconenat-sonic` 补丁实现 FullCone，源码树中没有独立的 `kmod-nft-fullcone` 包。`Settings.sh` 会自动检测源码树是否包含 `KernelPackage/nft-fullcone`，没有则自动从请求配置中剔除，避免 `defconfig` 校验误报。

> 完整二次开发手册（新增机型、修改配置合并顺序、理解预编译与本地 Docker 编译）见 **[docs/customization.md](docs/customization.md)**；CI 架构与脚本细节见 **[docs/build-system.md](docs/build-system.md)**。

---

## <a id="structure"></a>📂 仓库结构导览

```text
H5000M-CI-Qmodem/
├── .github/
│   ├── ci-config.json          # 唯一 CI 配置源：源码映射、8 个配置矩阵、时区/NTP
│   ├── actions/fluxdown-download/  # FluxDown 源码包多线程下载加速 Action
│   ├── scripts/                # CI 通用脚本（ci_config.py、打包、清理、环境初始化等）
│   └── workflows/              # 6 个工作流：MTK-AUTO / OWRT-ALL / WRT-BUILD / WRT-CORE / Auto-Clean / Cache-Clean
├── Config/                     # Kconfig 片段与 OWRT-DEFAULT.txt 出厂变量
│   ├── GENERAL.txt             # 全配置通用包与内核特性
│   ├── QMODEM-NEXT.txt         # 三种模组方案各自的包开关
│   ├── QMODEM.txt
│   ├── MODEM-PRO.txt
│   └── <机型-方案>.txt          # 8 个机型变体专属配置（含 X86 网卡/磁盘驱动）
├── Scripts/                    # OpenWrt 源码树内执行的定制脚本
│   ├── Packages.sh             # 第三方包拉取、QModem / modem-pro feed 隔离注册
│   ├── modem-pro-rustup-build.sh # 复制进 modem-pro 包目录的 rustup 交叉编译脚本（由 MODEMD/Compile 调用）
│   ├── Packages-OnlineUpgrade.sh # luci-app-online-upgrade 导入与结构断言
│   ├── Settings.sh             # 无线/主题/NTP/种子配置，生成 OTA 预设与版本标记
│   ├── OnlineUpgradePreset.sh  # v2.7 tag_rule / firmware_pattern / firmware-version 生成器
│   ├── check_defconfig.py      # defconfig 后 Kconfig 静默丢弃符号校验
│   ├── Handles.sh / VerifyWireless.sh / inject_airpi_prebuilt.py / patches/ ...
│   └── patches/                # 源码补丁目录
├── AP3000M-EEPROM/             # AP3000M 首次开机 EEPROM 检测与写入脚本
├── index.html + assets/        # GitHub Pages 在线固件门户（自动读取 Releases API 并分类展示）
├── docs/                       # 专题文档与本 README 矢量横幅
├── CHANGELOG.md                # 仓库演进变更记录
└── LICENSE                     # MIT License
```

### 在线固件门户

仓库根目录自带 `index.html` 与 `assets/` 并托管于 GitHub Pages：**<https://lianxia233.github.io/H5000M-CI-Qmodem/>**。

- 视觉与响应式：浅色毛玻璃卡片、双栏首屏与选型速览、吸顶导航、阅读进度条、章节高亮与平滑返回顶部；适配桌面（1440px+）、平板（820px）与手机（390px / 360px）宽度，仓库根目录带 `.nojekyll` 直接静态分发。
- 壁纸与外观：原有两张远程壁纸 URL（`window.WALLPAPERS`）原样保留，仓库内置 `assets/wallpaper.jpg` 字节不改动并作为「本地典藏壁纸」第三个缩略选项接入选项面板。支持三档白底预设（切换时同步模糊度/不透明度滑块）、自定义滑块持久化记忆与纯享壁纸模式（ESC 退出）。
- 下载与筛选：浏览器端请求 GitHub Releases API（单次拉取最近 100 个 Release，带会话缓存与刷新失败保留），按机型（H5000M / AP3000M / X86）与方案（QModem Next / 经典 QModem / Modem Pro）筛选、硬件卡一键跳转筛选、关键词搜索与排序。支持 ACG2（`gh.acg2.mom`）/ GHProxy / GitHub 直连三档下载源切换，以及复制文件名、主固件直链与 SHA256 校验值。
- 主固件规则：MTK 为 `*-sysupgrade.bin`，X86 为 `*-combined-efi.img.gz`（其余 5 种 UEFI/Legacy/VMDK/ISO 镜像收纳在「其余格式」折叠区）；解析器同时兼容 `<架构>-<YY.MM.DD>`（含分支段）与历史 `YYYYMMDD` 命名。
- 维护约束：HTML / CSS / JS 强制 LF 行尾、无 UTF-8 BOM（已在 `.gitattributes` 声明）；修改页面时不得替换 `window.WALLPAPERS` 两张原远程 URL 或改动 `assets/wallpaper.jpg` 原始文件，提交前需确认窄屏无横向溢出。

---

## <a id="faq"></a>❓ 常见问题（FAQ）

<details>
<summary><strong>手动构建 Modem Pro 时，为什么默认源码变成了 immortalwrt/master？</strong></summary>

`WRT-BUILD` 的 `SOURCE` 下拉默认值是 `immortalwrt/immortalwrt`，而 6 个 H5000M/AP3000M 配置的 `allowed_sources` 都包含全部 3 个源码仓库且未锁定。因此手动选 `*-modem-pro` 时若不改 `SOURCE`，会按官方 master 分支编译。若想要定时构建同款的 `owrt` 环境，请把 `SOURCE` 手动改为 `VIKINGYFY/immortalwrt`。
</details>

<details>
<summary><strong>H5000M 有 MT5700 和 MT5700M 两种模组插件之分吗？</strong></summary>

本仓库（`H5000M-CI-Qmodem`）区分的是 **QModem Next / 经典 QModem / Modem Pro** 三种管理方案，不在单次任务里按 MT5700 模组软件栈分叉；板载硬件模组同为鼎桥 MT5700M 蜂窝模组，软件层面统一由所选模组管理栈接管 AT/QMI/MBIM。
如果你需要固定同一套硬件每次同时产出 **`luci-app-mt5700`（Rust 新栈）** 与 **`luci-app-mt5700m`（经典栈）** 两套固件，请前往姊妹仓库 [OpenWRT-CI-H5000M](https://github.com/LianXia233/OpenWRT-CI-H5000M)。
</details>

<details>
<summary><strong>在线升级检查不到新版本 / 显示「未找到匹配固件」？</strong></summary>

按以下顺序排查：
1. 后台「系统 → 在线升级」查看当前的 `tag`、`tag_rule` 与 `firmware_pattern` 是否为 v2.7 新规则（`tag` 应为 `latest`，且有单独的 `tag_rule`）。旧固件请按[上文过渡方案](#ota)刷一次新包或改 UCI。
2. 确认 `tag_rule` 的源码分支与你的固件来源一致——例如设备跑的是 `VIKINGYFY-owrt` 分支构建的固件，而 Releases 最新版本是 `immortalwrt-master` 分支发布的，则不会被同一 `tag_rule` 匹配。
3. 检查代理 `https://gh.acg2.mom/` 在设备本地网络是否可达，或临时将代理留空直连 GitHub 测试。
</details>

<details>
<summary><strong>Fork 后为什么定时任务没跑，或者 Release 没清理？</strong></summary>

GitHub 对 Fork 仓库的 `schedule` 定时任务默认处于休眠/禁用状态，且公共 Fork 若 60 天无活动会被 GitHub 自动暂停定时任务。请先手动运行一次 `MTK-AUTO` / `OWRT-ALL` 并在 Actions 页面启用工作流；另外本仓库日常定时任务不会删除 Release，只有新版本发布成功后才清理同分组旧版本（属于正常设计）。
</details>

<details>
<summary><strong>X86 能不能用 VIKINGYFY 源码或 Modem Pro？</strong></summary>

当前不能。`ci-config.json` 为两个 X86 配置设置了 `pin_source: true` 和单一 `allowed_sources: ["immortalwrt/immortalwrt"]`；选择其他源码会被自动回退到官方 master（仅警告不报错）。如需 X86 的 Modem Pro，可自行 Fork 后参考现有 `H5000M-modem-pro` 新增一个 X86 配置并解除 `pin_source`。
</details>

---

## <a id="ecosystem"></a>🌐 仓库生态与鸣谢

### 同一维护者的固件 CI 矩阵

| 仓库 | 定位与差异 |
| :--- | :--- |
| **[OpenWRT-CI](https://github.com/LianXia233/OpenWRT-CI)** | 通用机型与多模组生态综合编译仓库（H5000M / AP3000M / FM350-GL / x86_64 等） |
| **[OpenWRT-CI-H5000M](https://github.com/LianXia233/OpenWRT-CI-H5000M)** | **专注 H5000M 单机型**：每次构建固定并行产出 `MT5700`（Rust 新栈）与 `MT5700M`（经典栈）两套互斥固件 |
| **[H5000M-CI-Qmodem](https://github.com/LianXia233/H5000M-CI-Qmodem)**（当前仓库） | H5000M / AP3000M / x86_64 × QModem Next / 经典 QModem / Modem Pro 三种方案矩阵 |

### 鸣谢

感谢以下开源项目与作者提供的底层支持与无私贡献：

- **ImmortalWrt** 与开源固件社区：系统底包与软件包生态
- **VIKINGYFY**：编译框架、基础配置与 `VIKINGYFY/immortalwrt` 源码分支
- **[FUjr/QModem](https://github.com/FUjr/QModem)** 与 QModem 贡献者：QModem 驱动生态与前端体系
- **[LianXia233](https://github.com/LianXia233)**：Modem Pro 统一方案、在线升级插件、模组插件与仓库维护
- **[FAN789](https://github.com/FAN789)**：风扇温控与网络模式切换插件生态
- 本项目代码与脚本基于 [MIT License](LICENSE) 开源（上游各独立软件包遵循其各自许可证）。

<div align="center">

---

**如果这套固件或构建模板对你有帮助，欢迎点亮 ⭐ Star 支持！**

[返回顶部](#top) · [Releases 下载](https://github.com/LianXia233/H5000M-CI-Qmodem/releases) · [提交 Issue](https://github.com/LianXia233/H5000M-CI-Qmodem/issues)

</div>
