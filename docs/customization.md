# 🛠️ Fork 二次定制与本地调试指南

> 本文面向希望修改本仓库为自己的专属固件仓库、新增机型/模组变体或调整编译参数的使用者。所有路径均以仓库根目录为基准。

---

## 目录

- [1. 五分钟 Fork 上线](#1-五分钟-fork-上线)
- [2. 修改默认 IP、Wi-Fi、主题与 NTP](#2-修改默认-ipwi-fi主题与-ntp)
- [3. 自定义软件包与第三方源](#3-自定义软件包与第三方源)
- [4. 新增机型或模组变体配置](#4-新增机型或模组变体配置)
- [5. 定制特定机型行为（AP3000M / H5000M / X86）](#5-定制特定机型行为)
- [6. 调整在线升级源为自己仓库](#6-调整在线升级源为自己仓库)
- [7. 本地 Docker 离线编译参考](#7-本地-docker-离线编译参考)
- [8. 二次开发常见踩坑](#8-二次开发常见踩坑)

---

## 1. 五分钟 Fork 上线

1. 点击仓库右上角 **Fork** 生成自己的仓库（公开仓库便于直接使用 GitHub Pages 和公开 Release）。
2. 进入你的仓库 **Settings → Actions → General**：
   - 确认 **Workflow permissions** 允许读写（仓库 YAML 本身已声明 `permissions: contents: write, actions: write`，通常默认即可）。
   - 确认允许 GitHub Actions 创建和批准 Pull Request（非必需，但部分上游更新步骤需要）。
3. 切到 **Actions** 标签页，点击 **"I understand my workflows, go ahead and enable them"** 启用全部工作流。
4. 打开 `WRT-BUILD` → **Run workflow**，选择一个配置（首次建议先用 `TEST = true` 跑一次配置预演，几分钟内即可验证配置与依赖解析是否畅通），通过后再用 `TEST = false` 编译正式固件。
5. （可选）开启在线固件门户：进入 **Settings → Pages → Build and deployment → Source** 选择 `Deploy from a branch`，分支选 `main`、目录选 `/(root)`。门户文件 `index.html` 与 `assets/` 中的 `REPO_OWNER` 和 `REPO_NAME` 若写死了 `LianXia233/H5000M-CI-Qmodem`，Fork 后需要一并改成你自己的用户名和仓库名，否则门户拉取的还是原仓库的固件。

> **PAT 脱敏与 CI 规范**：本仓库工作流使用 Node 24 原生版本的 Actions（如 `actions/checkout@v7`、`actions/cache/restore@v6`、`softprops/action-gh-release@v3`），推送产物仅用内置 `GITHUB_TOKEN`。请勿把个人 `ghp_...` Token 硬编码提交到任何脚本、README 或 YAML 中。

---

## 2. 修改默认 IP、Wi-Fi、主题与 NTP

出厂默认变量集中在 **`Config/OWRT-DEFAULT.txt`**。编辑该文件后重新构建即可全局生效，不必改 `WRT-CORE.yml`。

### 常用可修改项

| 变量名 | 当前默认 | 修改说明 |
| :--- | :--- | :--- |
| `WRT_IP` | `192.168.10.1` | LAN 口 IP 地址 |
| `WRT_PW` | `无`（即空密码） | root 初始登录密码 |
| `WRT_NAME` | `OWRT` | 路由器主机名 |
| `WRT_THEME` | `vantage` | 默认主题，支持 `vantage` / `argon` / `aurora`（主题包已在 `Packages.sh` 拉取） |
| `WRT_SSID` / `WRT_SSID_WIFI7` | `OWRT` | Wi-Fi 名称（H5000M 会优先读 `*_WIFI7` 变量，其余读通用变量） |
| `WRT_WORD` / `WRT_WORD_WIFI7` | `12345678` | Wi-Fi 密码（须为 8–63 位可打印 ASCII 字符，且不能含单引号 `'` 或反斜杠 `\`） |
| `WIFI_ENCRYPTION` | `psk-mixed` | 加密方式；也支持 `psk2+ccmp` 等 LuCI 标准加密串 |
| `WIFI_COUNTRY` | `CN` | 无线国家码 |
| `WIFI_2G_WIDTH` / `WIFI_5G_WIDTH` | `40` / `160` | 频宽数值；脚本按目标配置自动拼接前缀（H5000M 拼 `EHT`，AP3000M 拼 `HE`） |
| `WRT_TIMEZONE` / `WRT_ZONENAME` | `CST-8` / `Asia/Shanghai` | 系统时区字符串与 LuCI 区域名 |
| `WRT_NTP_SERVERS` | `"ntp.tencent.com time.cloudflare.com ntp.aliyun.com"` | 空格分隔的 NTP 列表 |

### 配置文件加载白名单机制

`.github/scripts/load-defaults.sh` 使用白名单 `DEFAULTS_WHITELIST` 只读取上列白名单内的键值并写入环境变量，不会盲目 `source` 整个文件。若你新增了自定义默认变量名，必须同步把它加进 `DEFAULTS_WHITELIST`，并在 `Scripts/Settings.sh` 中消费该变量。

### 默认主题的防覆盖设计

`Scripts/Settings.sh` 不仅把 LuCI collection 依赖替换为 `luci-theme-$WRT_THEME`，还会生成一次性初始化脚本 `40-luci-default-theme`（记录 `luci.main.theme_seeded`）。这保证：

- 首次刷机开机时默认进入你指定的主题；
- 用户后续在后台手动切换成别的主题后，再通过在线升级刷机，主题选择不会被出厂脚本强行改回。

---

## 3. 自定义软件包与第三方源

### 三种注入方式对比

| 方式 | 修改位置 | 适用场景 | 生效范围 |
| :--- | :--- | :--- | :--- |
| 临时追加 | Actions 手动触发页面的 `PACKAGE` 输入框 | 临时测试一个包或临时增删几个配置 | 单次构建（`WRT_PACKAGE` 在 `Settings.sh` 末尾追加进 `.config`） |
| 改静态配置片段 | `Config/GENERAL.txt`（全局共享）或 `Config/<机型-方案>.txt`（特定配置） | 长期增删某些包的开关 | 对应所有引用该片段的构建 |
| 引入新第三方包源码 | `Scripts/Packages.sh` 中的 `UPDATE_PACKAGE` 调用 | 新增 LuCI 应用或底层包，上游默认 feeds 里没有 | 所有构建（或包在对应机型片段中开启） |

### `UPDATE_PACKAGE` 的用法与黑名单机制

`Scripts/Packages.sh` 里已有现成的示例（详见文件第 71～105 行注释）：

```bash
# 格式：UPDATE_PACKAGE "目录名" "GitHub的owner/repo" "分支" "提取模式" "额外要清理或重命名的包名"
UPDATE_PACKAGE "momo" "nikkinikki-org/OpenWrt-momo" "main"
UPDATE_PACKAGE "openclash" "vernesong/OpenClash" "dev" "pkg"
UPDATE_PACKAGE "passwall" "Openwrt-Passwall/openwrt-passwall" "main" "pkg"
```

- 第 4 个参数 `pkg`：表示从仓库中提取指定的子目录包（第 5 个参数指定包名列表），避免整仓杂包污染依赖；不传则拉取仓库整包。
- 函数内置旧包清理：拉取同名目录前会先把同名旧包从源码树/feeds 中移除，避免同一 LuCI 包在源码里出现两份 Makefile 互相冲突。
- 拉完后仍然需要对应的 `.config` 片段里有 `CONFIG_PACKAGE_xxx=y` 才会真正编译进固件；建议在长期配置片段里开启，并在构建日志里确认 `check_defconfig.py` 没有报该符号被丢弃。

---

## 4. 新增机型或模组变体配置

假设你想新增一个基于 `chasey-dev` 源码的 `X86-modem-pro`（解除 X86 限制并支持 Modem Pro），标准步骤如下：

### ① 在 `ci-config.json` 增加配置条目

在 `configs` 数组中新增一项（保持 JSON 语法合法）：

```json
{
  "name": "X86-modem-pro",
  "workflow": "OWRT-ALL",
  "source": "VIKINGYFY/immortalwrt",
  "arch": "x86-64",
  "model": "x86 通用平台",
  "variant": "modem-pro",
  "allowed_sources": ["immortalwrt/immortalwrt", "VIKINGYFY/immortalwrt"]
}
```

> 注意 `source` 必须存在于顶层 `sources` 映射里；`workflow` 决定它被哪个定时任务构建（如果你想让它归入 `OWRT-ALL` 就在此写 `OWRT-ALL`）。

### ② 新建对应的 `Config/<name>.txt` 片段

创建 `Config/X86-modem-pro.txt`：把现有 `Config/X86-qmodem-next.txt` 复制一份作为基础（里面包含 X86 所需的 NVMe/AHCI/网卡/无线 USB 驱动配置），无需重复写 `GENERAL.txt` 或 `MODEM-PRO.txt` 已有的内容。

### ③ 同步 `WRT-BUILD.yml` 下拉选项

`WRT-BUILD.yml` 的 `inputs.CONFIG.options` 是 GitHub UI 的静态列表，需手动追加一行 `- X86-modem-pro`，这样手动页面才能选到它（若只想定时构建，不追加也不影响 `ci_config.py matrix`）。

### ④ 检查 `Packages.sh` 与 `package-firmware.sh` 的机型分支匹配

- `Packages.sh` 判断 Modem Pro 用的是 `[[ "${WRT_CONFIG:-}" == *modem-pro ]]` 与 `!= *modem-pro`，新配置名含 `modem-pro` 会自动走 Modem Pro 分支，无需额外改判断。
- `OnlineUpgradePreset.sh` 判断 X86 用的是 `case "$WRT_CONFIG" in X86-*)`：
  - 新配置以 `X86-` 开头 → 自动匹配 `combined-efi.img.gz` 的 OTA 规则；
  - `OnlineUpgradePreset.sh` 的 OTA 正则只取 `WRT_CONFIG`（`X86-modem-pro`）和 `WRT_ARCH`（`x86-64`），不需要改脚本即可工作。

---

## 5. 定制特定机型行为

### AP3000M：EEPROM 脚本与风扇预编译

- **EEPROM 注入逻辑**：`Scripts/Handles.sh`（仅当 `WRT_CONFIG` 含 `AP3000M`）把 `AP3000M-EEPROM/` 下的模板复制到 `files/lib/firmware/mediatek/mt7981_eeprom_mt7976_dbdc.bin`，把 `99-ap3000m-eeprom` 复制到 `files/etc/uci-defaults/99-ap3000m-eeprom` 并按 `WIFI_5G_WIDTH` 改写其中的 `radio1.htmode`（随后 chmod +x）。首次启动由 OpenWrt uci-defaults 机制执行一次。
  - 若设备 `/dev/mmcblk0p2` 前 4 字节已经是有效芯片标识 `81 79 00 00`，脚本会**自动跳过**，不会覆盖原厂的射频校准数据。
  - 如果你确认某批设备需要强制刷模板，请勿在生产固件里直接删保护条件（覆盖错误 MAC 或错误的射频参数有硬件合规风险），应先备份原厂 `/dev/mmcblk0p2` 分区（`dd if=/dev/mmcblk0p2 of=/tmp/factory.bin`）。
- **风扇 Rust 预编译**：`WRT-CORE.yml` 的 `Prebuild AirPi Rust Binary (AP3000M)` 步骤会把编译好的 `airpi-fanctl` 交给 `Scripts/inject_airpi_prebuilt.py` 注入包构建规则；预编译失败时固件构建仍能回退源码编译。如果你修改了 `luci-app-airpi-fancontrol` 的目录结构，注意检查 `WRT-CORE.yml` 中的 `PKG_DIR` 路径断言。

### H5000M：风扇与模组配置

- 设备片段 `Config/H5000M-*.txt` 都包含 `CONFIG_PACKAGE_luci-app-h5000m-fancontrol=y`。
- H5000M 的 `WRT_CONFIG` 含 `H5000M` 时，`Settings.sh` 自动给无线 `htmode` 使用 `EHT` 前缀（Wi-Fi 7 的 802.11be 模式）。若你的自定义配置名不是 `H5000M-*` 而是 `MT5700-*` 等且仍用于 H5000M 硬件，需要同步调整 `Settings.sh` 中的匹配判断，否则 Wi-Fi 会按 `HE`（Wi-Fi 6 模式）生成默认值。

### X86：镜像格式与 Legacy BIOS OTA

`OnlineUpgradePreset.sh` 默认给 X86 选择 UEFI 磁盘镜像 `combined-efi.img.gz`。如果你的服务器是 Legacy BIOS 引导，除了下载 `-combined.img.gz` 刷入外，还应将 LuCI「在线升级」里的 `firmware_pattern` 中的 `combined-efi` 改为 `combined`（或通过 Fork 修改 `OnlineUpgradePreset.sh` 中的 X86 分支），否则 OTA 会一直下载 EFI 版镜像。

---

## 6. 调整在线升级源为自己仓库

如果不改仓库名、直接 Fork，设备里的默认 `repo` 选项仍然指向原仓库 `LianXia233/H5000M-CI-Qmodem`，导致在线升级去检查原作者的 Release 而非你自己的！

有两种修正方式：

1. **改脚本默认常量**：把 `Scripts/OnlineUpgradePreset.sh` 中的 `UPGRADE_REPO` 默认值改为你的仓库名：
   ```bash
   UPGRADE_REPO="${ONLINE_UPGRADE_SOURCE_REPO:-你的用户名/你的仓库名}"
   ```
   （也可同时在 `WRT-CORE.yml` 调 `Settings.sh` 前向环境变量导出 `ONLINE_UPGRADE_SOURCE_REPO`。）
2. **只改单台设备**：登录设备 SSH 执行 `uci set online-upgrade.settings.repo='你的用户名/你的仓库名' && uci commit online-upgrade`。

> 同时确认你的 Releases 已开启了公开访问（仓库 Public），且 Tag 格式保持由 `WRT-CORE` 生成的 `<配置>-<owner>-<分支>-<日期>` 未变，这样 `tag_rule` 与 `firmware_pattern` 才能一一匹配上。

---

## 7. 本地 Docker 离线编译参考

CI 脚本大部分通过环境变量驱动，本地用 Docker 复刻编译建议直接用对应分支的 ImmortalWrt 官方构建镜像，手动按仓库步骤执行：

推荐使用干净的 **Ubuntu 26.04**（与 CI 的 `ubuntu-26.04` Runner 一致）Docker 容器或 WSL2 发行版，依赖包列表可直接参考 `.github/scripts/setup-build-env.sh` 与 `.github/scripts/patch-init-env.py`（后者处理上游初始化脚本对 Ubuntu 代号的检查）：

```bash
# 宿主机已安装 Docker 时，启动一个干净构建容器（挂载本地仓库到 /ci）
docker run -it --rm -v "$PWD":/ci -w /build ubuntu:26.04 bash
apt-get update
# 后续按仓库 .github/scripts/setup-build-env.sh 安装编译依赖、克隆源码执行下方步骤
```

若要在本地完整模拟 CI 的源码定制脚本链：

1. `git clone https://github.com/immortalwrt/immortalwrt.git -b master wrt && cd wrt`
2. 导出必要环境变量（关键变量不能缺，否则部分脚本走兜底分支）：
   ```bash
   export GITHUB_WORKSPACE="$(dirname "$PWD")"
   export WRT_CONFIG="H5000M-qmodem-next" WRT_VARIANT="qmodem-next" \
          WRT_ARCH="aarch64" WRT_MODEL="Hiveton H5000M (MT5700M)" \
          WRT_INFO="immortalwrt" WRT_BRANCH="master"
   ```
3. 依次执行 `./scripts/feeds update -a && ./scripts/feeds install -a` 后，按 `WRT-CORE.yml` 中的顺序调用 `Packages-OnlineUpgrade.sh` → `Packages.sh` → `Handles.sh` → 拼接三个 `.txt` 配置到 `.config` → `Scripts/Settings.sh` → `make defconfig` → `check_defconfig.py`。
4. 正式本地编译可执行 `make -j$(nproc) download && make -j$(nproc)`。

> 本地非 CI 环境下 `OnlineUpgradePreset.sh` 检测到 `WRT_CONFIG` 或 `WRT_INFO` 为空会自动跳过（只打 `::warning`），这是正常的防御设计；如果你希望本地编译也生成 OTA 预设，请按上面第 2 步把这两个环境变量补上，并确保 `GITHUB_WORKSPACE` 指向仓库根目录。

---

## 8. 二次开发常见踩坑

- **`make defconfig` 静默丢包**：在 `Config/*.txt` 里写了包名，但包还没被 `Packages.sh` 克隆或未被 `feeds install` 链接到 `package/feeds/`，`defconfig` 会直接丢弃该符号。仓库通过 `check_defconfig.py` 对比 `.config.requested` 把这类错误变成显式失败——遇到报错先检查 `Packages.sh` 中的包目录结构与 `feeds.conf`。
- **源码树不存在的内核包**：`kmod-nft-fullcone` 在官方主线存在，但在 `VIKINGYFY/immortalwrt`（使用 `fullconenat-sonic` 补丁）不存在。`Settings.sh` 已做自动剔除，不要自己硬编码删源码，也不要手动加 `=m` 绕过。
- **CRLF 换行符**：Windows 下编辑 `Scripts/*.sh` 或 `Makefile` 后提交可能带入 `\r\n`，导致路由器端 ash 报 `not found` 或脚本解释器找不到 `/bin/sh\r`。提交前确保仓库 `.gitattributes` 将 `.sh` 统一按 LF 处理。
- **`TEST=true` 不发布 Release**：`package-firmware.sh` 在 `WRT_TEST=true` 时跳过产物打包和 `WRT_KVER` 提取，发布步骤同样跳过——这是用来验证配置矩阵和包解析的预演模式，不会污染 Releases。
- **不要在公开仓库或 Issue 中粘贴敏感凭据**：包括 GitHub Token、订阅链接、机场节点域名/IP、家庭宽带公网 IP 等。配置示例请用 RFC 5737 文档保留段（如 `192.0.2.0/24`）与示例域名 `example.com`。

<div align="center">

[← 返回 README](../README.md) · [查看云编译系统架构文档](build-system.md)

</div>
