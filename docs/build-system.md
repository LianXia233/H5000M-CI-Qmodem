# 🏗️ 云编译系统架构与流水线原理

> 本文档深入说明 `H5000M-CI-Qmodem` 的配置驱动架构、`ci_config.py` 解析逻辑、`WRT-CORE` 流水线各阶段职责、Rust 预编译方案以及产物与在线升级规则。日常使用与刷机说明请返回 [README](../README.md)。

---

## 目录

- [1. 总体架构：薄工作流 + 单一配置源](#1-总体架构薄工作流--单一配置源)
- [2. `ci-config.json` 配置模式](#2-ci-configjson-配置模式)
- [3. `ci_config.py` 解析规则与命令](#3-ci_configpy-解析规则与命令)
- [4. `WRT-CORE.yml` 全流程拆解](#4-wrt-coreyml-全流程拆解)
- [5. 模组包与 Feed 隔离机制](#5-模组包与-feed-隔离机制)
- [6. Rust 后端预编译方案](#6-rust-后端预编译方案)
- [7. 产物命名、打包与发布清理](#7-产物命名打包与发布清理)
- [8. 在线升级预设与版本标记](#8-在线升级预设与版本标记)
- [9. 缓存与 Actions 清理机制](#9-缓存与-actions-清理机制)

---

## 1. 总体架构：薄工作流 + 单一配置源

仓库将「构建目标定义」与「编译执行流程」彻底分离：`.github/ci-config.json` 是唯一事实来源，工作流 YAML 不硬编码机型分支或架构。

```mermaid
flowchart TD
    subgraph Triggers["触发入口"]
        A1[MTK-AUTO<br/>每周一 05:00 CST / 手动]
        A2[OWRT-ALL<br/>每周一 05:00 CST / 手动]
        A3[WRT-BUILD<br/>手动单配置]
    end

    subgraph MatrixJobs["矩阵 / 解析层"]
        M1[ci_config.py matrix<br/>按 workflow 字段筛选配置]
        M2[ci_config.py resolve<br/>校验 CONFIG 与 SOURCE]
    end

    C[.github/ci-config.json<br/>sources / configs / settings]
    K[WRT-CORE.yml<br/>可复用编译核心 workflow_call]
    O[GitHub Release<br/>独立 Tag + 固件 + 正文 SHA256]
    CL[clean-old-releases.sh<br/>同组前缀清理]

    C --> M1
    C --> M2
    A1 --> M1
    A2 --> M1
    A3 --> M2
    M1 --> K
    M2 --> K
    K --> O --> CL
```

| 工作流 | 作业结构 | 矩阵来源 | 并发策略 |
| :--- | :--- | :--- | :--- |
| `MTK-AUTO` | `matrix` → `config`（matrix job） | `ci_config.py matrix --workflow MTK-AUTO` 输出 6 个 MTK 配置 | `fail-fast: false`，`concurrency` 不取消进行中的同分支构建 |
| `OWRT-ALL` | `matrix` → `config`（matrix job） | `ci_config.py matrix --workflow OWRT-ALL` 输出 2 个 X86 配置 | 同上 |
| `WRT-BUILD` | `resolve` → `config` | `ci_config.py resolve` 处理手动所选 `CONFIG` 与 `SOURCE` | 单目标编译 |
| `WRT-CORE` | 单个核心作业 `build`（`workflow_call`） | 接收调用方传入的 `WRT_CONFIG` / `WRT_REPO` / `WRT_BRANCH` / `WRT_SOURCE` 等 | 由调用方矩阵控制并行度 |

所有工作流顶层统一设置 `env.TZ: Asia/Shanghai` 并声明最小必要权限 `permissions: { contents: write, actions: write }`，因此发布 Release、删除旧 Release/Tag、清理历史运行记录都使用 GitHub 自动注入的 `secrets.GITHUB_TOKEN` 即可完成。

---

## 2. `ci-config.json` 配置模式

顶层字段说明：

| 字段 | 类型 | 说明 |
| :--- | :--- | :--- |
| `schema` | number | 配置结构版本（当前为 `1`） |
| `settings.runs_on` | string | 所有构建作业运行环境，固定为 `ubuntu-26.04` |
| `settings.timezone` / `default_timezone` / `default_zonename` | string | 时区配置，分别为 `Asia/Shanghai` 与 `CST-8` |
| `settings.default_ntp_servers` | string[] | 默认 NTP 列表：`ntp.tencent.com`、`time.cloudflare.com`、`ntp.aliyun.com` |
| `sources` | object | 键为 `owner/repo`，值为 `{ "branch": "..." }` 的分支映射表 |
| `configs` | array | 编译目标定义列表（当前共 8 项） |

`configs[]` 内每个条目的字段：

| 字段 | 必填 | 含义 |
| :--- | :--- | :--- |
| `name` | 是 | 配置唯一名称，同时作为 `WRT_CONFIG` 与固件文件名前缀 |
| `workflow` | 是 | 归属的定时矩阵工作流名（`MTK-AUTO` 或 `OWRT-ALL`），`ci_config.py matrix` 依此过滤 |
| `source` | 是 | **定时构建默认使用的源码**（对应 `sources` 中的键） |
| `arch` | 是 | 产物架构标识（`aarch64` 或 `x86-64`），写入 `WRT_ARCH` |
| `model` | 是 | 写入 Release 正文的机型描述（`WRT_MODEL`） |
| `variant` | 是 | 模组方案标识（`qmodem-next` / `qmodem` / `modem-pro`），写入 `WRT_VARIANT` 并决定叠加哪个方案配置文件 |
| `allowed_sources` | 是 | 手动触发时允许的源码白名单；数组中列出的仓库也必须先存在于 `sources` 映射中 |
| `pin_source` | 否 | 若为 `true`，手动传入非默认源码时**不报错而是强制回退**到 `cfg.source`（两个 X86 配置启用） |

> **维护须知**：`WRT-BUILD.yml` 顶部的 `inputs.CONFIG.options` 与 `inputs.SOURCE.options` 是 GitHub `workflow_dispatch` 静态下拉列表（GitHub UI 不支持从 JSON 动态生成下拉框）。新增配置后，除了改 `ci-config.json`，还需同步往 `WRT-BUILD.yml` 的 `options` 追加一项；运行时 `ci_config.py resolve` 仍会二次校验合法性。

---

## 3. `ci_config.py` 解析规则与命令

脚本位于 `.github/scripts/ci_config.py`，只依赖 Python 标准库，可在本地直接测试：

```bash
# 生成定时矩阵（输出 {"include":[...]} 紧凑 JSON）
python3 .github/scripts/ci_config.py matrix --workflow MTK-AUTO

# 解析手动构建目标（支持 gha / json / env 三种输出格式）
python3 .github/scripts/ci_config.py resolve --config H5000M-modem-pro --source VIKINGYFY/immortalwrt --format gha

# 列出全部配置名 / 查询 settings 中的键（setting 后接位置参数 key）
python3 .github/scripts/ci_config.py list-configs
python3 .github/scripts/ci_config.py setting runs_on
```

### `resolve_target` 解析优先级

1. **选择源码**：`chosen = 传入 source（非空时） or cfg["source"]`。
2. **仓库与分支合法性**：
   - `chosen` 不在 `sources` 中 → 报错退出。
   - `chosen` 不在 `allowed` 中 → 若 `pin_source: true` 则打印 `::warning` 并将 `chosen` 重置为 `cfg["source"]`；否则 `fail` 报错终止。
3. **推导元数据**：`branch` 查表 `sources[chosen].branch`（用户无法手填分支），`info = chosen.split("/")[0]`（即源码 owner，用于 Tag 与 OTA `tag_rule`），`arch` / `model` / `variant` 取自配置定义。
4. **结果注入**：工作流通过 `--format gha` 将 `config`、`source`、`branch`、`arch`、`model`、`variant` 写入 `$GITHUB_OUTPUT` 并传给 `WRT-CORE`；进入 `WRT-CORE` 后再用 `--format env` 输出 `WRT_ARCH` / `WRT_MODEL` / `WRT_VARIANT` / `WRT_INFO` 到 `$GITHUB_ENV`。

---

## 4. `WRT-CORE.yml` 全流程拆解

核心工作流只接受 `workflow_call`（无 `workflow_dispatch`），因此只能在 Actions 页面运行 `MTK-AUTO`、`OWRT-ALL` 或 `WRT-BUILD` 来间接触发它。

| 阶段 | 关键步骤 | 实现细节 |
| :--- | :--- | :--- |
| ① 环境初始化 | Checkout / 时间与日期变量 / 初始化构建环境 | 计算 `WRT_DATE`（Tag 时间戳 `YY.MM.DD-HH.MM.SS`）与 `WRT_DATE_DOT`（资产与版本标记用的 `YY.MM.DD`）；`patch-init-env.py` 兼容 Ubuntu 26.04 下上游脚本分支判断 |
| ② 缓存恢复 | `Check Caches (Toolchain & ccache)` / `Check Caches (Download)` | 使用 `actions/cache/restore@v6`；工具链 key 含 `WRT_TARGET` / `WRT_INFO` / `WRT_BRANCH` 并带前缀回退，`dl` key 按 `WRT_INFO` + `WRT_BRANCH` 跨机型共享 |
| ③ Feeds 与源码加速 | `select-apt-mirror.sh` / `setup-build-env.sh` / `update-feeds.sh` | `fluxdown-download` 多线程下载包源，隔离干净的工作目录 `./wrt` |
| ④ 包导入 | `Packages-OnlineUpgrade.sh` → `Packages.sh` / `Handles.sh` | 必须先于 `defconfig` 导入 `luci-app-online-upgrade` 等包，否则 `CONFIG_PACKAGE_*` 会被 Kconfig 丢弃；HomeProxy 预置数据在 `Handles.sh` 处理 |
| ⑤ Rust 后端预编译 | `Prebuild AirPi Rust Binary` / `modem-pro` 预编译 / `Precompile online-upgrade` | 详见[第 6 节](#6-rust-后端预编译方案) |
| ⑥ 配置合并与预设 | `Custom Settings` / `Verify Wireless Defaults` | 拼接片段（见下方顺序）→ `Settings.sh` 生成种子配置与 OTA 预设 → 校验 `firmware-version` 五个字段及 `VERSION == WRT_DATE_DOT` |
| ⑦ Kconfig 断言 | `make defconfig` + `check_defconfig.py` | 合并后的请求配置先备份为 `.config.requested`，`defconfig` 后逐符号比对是否被静默丢弃（含 qmodem / 前端 / 驱动符号） |
| ⑧ 编译与打包 | OpenWrt `make` / `package-firmware.sh` | `WRT_TEST=true` 时仅验证到配置阶段并跳过编译与发布 |
| ⑨ 发布与清理 | `softprops/action-gh-release@v3` / `Clean Old Releases` | 见[第 7 节](#7-产物命名打包与发布清理)；缓存保存放在末尾用 `always()` 触发（`actions/cache/save@v6`） |

### 配置片段合并顺序

`Custom Settings` 步骤中的顺序为：

```bash
cat "$WRT_CONFIG_FILE" Config/GENERAL.txt "$VARIANT_FILE" >> .config
```

1. `Config/<WRT_CONFIG>.txt`（机型目标 profile、SoC/无线/风扇专属包，如 H5000M 的 `luci-app-h5000m-fancontrol`、AP3000M 的 `luci-app-airpi-fancontrol` 与 Wi-Fi 固件、X86 的 71 项磁盘/网卡驱动）。
2. `Config/GENERAL.txt`（通用核心包：HomeProxy、EasyTier、netmode、Samba4、在线升级等）。所有模式（包括 `TEST=true`）都会加载 `GENERAL.txt`，保证预演 `.config` 与正式固件一致。
3. 方案片段 `$VARIANT_FILE`：
   - `variant == qmodem` → `Config/QMODEM.txt`
   - `variant == modem-pro` → `Config/MODEM-PRO.txt`
   - 其他（`qmodem-next`）→ `Config/QMODEM-NEXT.txt`
4. 追加 `CONFIG_CCACHE=y` → 运行 `Settings.sh`（其中会追加主题包、按需删除源码树不存在的 `kmod-nft-fullcone`，并在最后追加可选的 `Config/PRIVATE.txt` 与手动 `PACKAGE` 文本）。

---

## 5. 模组包与 Feed 隔离机制

`Scripts/Packages.sh` 中的核心分支逻辑（注意顶层 Shell 脚本自带 `set -e` 严格失败检查）：

### QModem 变体（`*-qmodem-next` 与 `*-qmodem`）

- `UPDATE_PACKAGE "qmodem" "FUjr/QModem" "main"` 拉取仓库，同时克隆 `LianXia233/luci-app-qmodem-generic`。
- **为什么用 `src-link` feed 而不是直接放 `package/`？** QModem 仓库顶层没有 `Makefile`，包定义分散在 `application/` 与 `luci/` 等二级目录中。若直接把仓库克隆到 `package/QModem`，OpenWrt `package/` 的顶层扫描不会递归命中子目录 Makefile，导致 `luci-app-qmodem` 等包静默缺失。
  因此脚本将克隆目录移到源码树同级的 `../QModem`，在 `feeds.conf` 写入 `src-link qmodem <绝对路径>`，并执行 `./scripts/feeds update qmodem` 和 `./scripts/feeds install -a -p qmodem`，把包正确链接进 `package/feeds/qmodem/`。
- **版本号清洗**：`FIX_QMODEM_VERSION` 将上游 `version.mk` 里类似 `1.2.3-rc1` 的连字符后缀改成下划线 `1.2.3_rc1`，避免新版 `apk` 包管理器拒绝非语义化连字符版本格式。

### Modem Pro 变体（`*-modem-pro`）

- **彻底跳过** `FUjr/QModem` 与 `luci-app-qmodem-generic` 的克隆和 feed 注册，防止 feed 内 `qmodem-generic` 等依赖项反向拉起 `qmodem` 核心包。
- `UPDATE_PACKAGE "modem-pro-unified" "LianXia233/modem-pro-unified" "main"` 拉取统一后端，随后把其规范整理成单包目录 `../modem-pro-feed/modem-pro/`（只复制包构建必要文件并清理 `target` 目录），注册为本地 feed 并安装到 `package/feeds/modem_pro/`。
- 复制到 feed 子目录后、`scripts/feeds` 注册前，`Packages.sh` 用内联 Python 把上游 Makefile 中 `MODEM_PRO_HOST_RUST=1` 分支的 `MODEMD/Compile` 替换为带 `MODEM_PRO_RUSTUP_HOOK` 标记的实现（带替换次数断言与幂等检查），并把 `Scripts/modem-pro-rustup-build.sh` 复制到 feed 包目录（`chmod 0755`）。`MODEMD/Compile` 宏只执行一行 `sh "$(CURDIR)/modem-pro-rustup-build.sh" ...` 并传入 make 变量参数，不在宏内写任何 `$$` shell 变量（详见第 6 节关于 make 多层展开转义的说明）。
- `MODEM-PRO.txt` 显式把所有 QModem 相关包置 `n`，`Settings.sh` 还会执行 `.config` 包定义存在性防御检查。

### AP3000M 风扇包守卫

`luci-app-airpi-fancontrol` 的上游 Makefile 在未注入 `AIRPI_PREBUILT` 时会 `include $(TOPDIR)/feeds/packages/lang/rust/rust-package.mk`。自 `immortalwrt/packages` 移除 `lang/rust` 后，该文件不存在会让 GNU make 在 `DUMP=1` 元数据扫描阶段解析失败，导致 `luci-app-airpi-fancontrol` 被静默丢弃（不进 `defconfig`、不进 `make download`、不进固件插件列表）。`Packages.sh` 仅在 `$(wildcard $(TOPDIR)/feeds/packages/lang/rust/rust-package.mk)` 非空时才保留 `PKG_BUILD_DEPENDS:=rust/host` 与该 `include`；随后 `Prebuild AirPi Rust Binary` 通过 `Scripts/inject_airpi_prebuilt.py` 注入 `AIRPI_PREBUILT:=1` 使其直接走预编译二进制安装分支。

---

## 6. Rust 后端预编译方案

本仓库在三条路径上使用宿主 Rust 官方工具链（`rustup`），绕开 OpenWrt `buildroot` 自带 Rust 工具链从源码编译 rustc/LLVM 的重负载。

> **2026-12 上游 Rust 布局变更（本次 `*-modem-pro` 编译失败根因）**：`immortalwrt/packages` 提交 `3a9f8b5d`（`rust: remove the Rust toolchain`，2026-12-20 16:16 UTC 批次提交，在 12-21 11:28 成功构建与 12-28 定时构建之间生效）删除了 `lang/rust`，宿主 Rust 工具链改由主源码 `tools/rust` 提供并安装到 `staging_dir/host/bin`。该副本只打包宿主 `std`（目标 `std` 由独立的 `libstd-rust` 包构建到专用 sysroot），而主源码顶层 `Makefile` 会执行 `export PATH:=$(TOPDIR)/staging_dir/host/bin:$(PATH)`，包编译目标又导出 `PATH=$(TARGET_PATH_PKG)`，使裸 `cargo` 优先命中 `staging_dir/host/bin/cargo` 并报 `error[E0463]: can't find crate for core`。同时 `tools/Makefile` 在 `CONFIG_USE_RUST_TOOLCHAIN=y` 时把 `rust` 纳入 `tools-y`，导致旧的 `make toolchain/install` 连带源码编译 `tools/rust`（本次在 AP3000M 上耗时约 1 小时 40 分钟）。

| 预编译目标 | 触发条件 | 交叉链接方案 | 产物与回退策略 |
| :--- | :--- | :--- | :--- |
| `luci-app-airpi-fancontrol` 的 `airpi-fanctl`（AP3000M 风扇守护进程） | `WRT_CONFIG` 包含 `AP3000M` 且非 `TEST` | **零依赖纯 Rust**：Runner rustup 的 `aarch64-unknown-linux-musl` target + 从 `rustc --print sysroot` 定位的 `rust-lld` 绝对路径自包含静态链接；**不再执行 `make toolchain/install`**，并显式指定配套 `RUSTC` | 通过 `AIRPI_PREBUILT=1` / `AIRPI_PREBUILT_BIN` 传给包 Makefile；包内 `rust-package.mk` 已加存在守卫。预编译失败仍保留子 shell 回退清理与撤销注入兜底，但上游 feed 移除 `lang/rust` 后源码回退不可用（日志会明确告警） |
| `modemd`（Modem Pro 核心守护进程） | `WRT_CONFIG` 包含 `modem-pro` 且非 `TEST` | `MODEM_PRO_HOST_RUST=1` + `MODEM_PRO_RUSTUP_HOOK`：宏只调用包目录下的 `modem-pro-rustup-build.sh`（传 `PKG_BUILD_DIR` / `RUST_TARGET` / `CARGO_TARGET_DIR` / 版本号 / `PKG_INSTALL_DIR` / `TARGET_CC_NOCACHE` / `firstword $(TARGET_AR)`）。脚本内用 `MODEM_PRO_RUSTUP`（或 PATH/`~/.cargo/bin/rustup`）经 `rustup which cargo` / `rustup which rustc` 取真实二进制（显式传 `RUSTC` 配对），按 `rustc -vV` 的 `host` 三元组取 `<sysroot>/lib/rustlib/<host>/bin/rust-lld` 作为链接器（自包含 musl 静态链接）；`ring` 的 C 代码用 `CC_aarch64_unknown_linux_musl` / `AR_aarch64_unknown_linux_musl` 编译 | 编译前 `Setup Host Rust Toolchain (Modem-Pro)` 步骤用解析出的 rustc + `rust-lld` 编译临时 `fn main(){}` 并断言 `ARM aarch64` 静态 ELF，秒级 fail-fast；包内编译后安装到 `$(PKG_INSTALL_DIR)/bin/modemd` 并进入固件打包 |

> **为什么 `MODEMD/Compile` 必须调用外部脚本而不是内联多行 shell？** OpenWrt buildroot 通过 `$(eval $(call ...))` 生成包 stamp 目标，目标配方在执行时还会再展开一次，因此宏文本实际经历**两次** make 展开。若在宏里写 `$$RUSTUP_BIN`，第一次展开变成 `$RUSTUP_BIN`，第二次被 make 当成单字符变量 `$R` 吃掉首字母，shell 实际收到字面量 `USTUP_BIN`（同理 `$$HOME` 变成 `OME`、`$$CARGO_BIN` 变成 `ARGO_BIN`）。把逻辑放进独立 POSIX sh 脚本后，宏内只剩 `$(VAR)` 形式的 make 变量（第一次展开后即展开为不含 `$` 的路径/工具名），两次展开结果完全一致，与转义层数彻底解耦。
| `luci-app-online-upgrade`（OTA 后端） | 所有非 `TEST` 构建 | Runner rustup stable + `aarch64-unknown-linux-musl` / `x86_64-unknown-linux-musl` target；**C 编译与最终链接使用 OpenWrt 工具链中的交叉 gcc**（处理 `ring` 的 C/汇编部分） | 显式按 `.config` 的 `CONFIG_TARGET_ARCH_PACKAGES` 选择三元组（aarch64 加 `-C target-cpu=cortex-a53`），输出静态 musl ELF 到包内 `root/usr/bin/online-upgrade`（`opt-level=z` / `lto` / `strip`） |

---

## 7. 产物命名、打包与发布清理

### 打包白名单与重命名

`.github/scripts/package-firmware.sh` 在源码树 `./wrt` 下执行：

1. 删除 `buildinfo` / `json` / `sha256sums` / `packages` 后缀的元文件。
2. 在 `bin/targets/` 中查找文件名含 `WRT_TARGET` 的文件，剥掉平台与 squashfs 前缀得到短标识 `IMG_SLUG`。
3. 仅接受 6 种 `IMG_SLUG`：`sysupgrade`、`factory`、`combined`、`combined-efi`、`image`、`image-efi`，重命名为：
   `<WRT_CONFIG>-<WRT_ARCH>-<WRT_DATE_DOT>-<IMG_SLUG>.<EXT>`。
4. 架构段自检：把新文件名剥掉 `WRT_CONFIG-` 前缀与 `-WRT_DATE_DOT-` 后缀，余下部分必须严格等于 `WRT_ARCH`（正确处理了 `x86-64` 自带连字符的情况）。
5. 发布前二次检查 `upload/` 非空且每个文件名都匹配固件后缀白名单（`sysupgrade.bin`、`factory.bin`、`combined(-efi).img.gz`、`.vmdk`、`image(-efi).iso`）。非白名单文件（例如若源码产生了 `.itb` 命名但未在允许列表内）会直接报错拒绝发布。
6. 生成标准 `sha256sum *` 输出，以多行环境变量 `WRT_SHA256_TABLE` 追加到 `$GITHUB_ENV`，嵌入 Release 正文末尾。

### Release Tag 与正文内容

由 `softprops/action-gh-release@v3`（Node 24 运行时）创建：

- **Tag 格式**：`<WRT_CONFIG>-<WRT_INFO>-<WRT_BRANCH>-<WRT_DATE>`，例如 `H5000M-modem-pro-VIKINGYFY-owrt-26.12.21-11.36.22`。
- **正文内容**：机型描述、模组方案（`WRT_VARIANT`）、源码仓库 URL、分支与 commit hash、登录 IP/密码、默认 SSID/密码、内核版本（`WRT_KVER`）、LuCI 插件列表（`WRT_LIST`）以及 SHA256 校验代码块。

### 发布后的同组清理

发布成功且非 `TEST` 模式后执行：

```bash
bash .github/scripts/clean-old-releases.sh \
  --group-prefix "${WRT_CONFIG}-${WRT_INFO}-${WRT_BRANCH}-" \
  --keep-tag "${WRT_CONFIG}-${WRT_INFO}-${WRT_BRANCH}-${WRT_DATE}"
```

- **隔离粒度**：`配置 + 源码owner + 分支`。因此 `H5000M-qmodem` 与 `H5000M-qmodem-next` 互不影响；同配置分别用 `master` 和 `owrt` 手动构建也各自保留最新版。
- 清理步骤 `continue-on-error: true`：GitHub API 偶发抖动不会把已经成功上传固件的编译标记为失败。

---

## 8. 在线升级预设与版本标记

`Scripts/OnlineUpgradePreset.sh` 由 `Settings.sh` 调用（前置条件：`WRT_CONFIG` 与 `WRT_INFO` 非空，且 `.config` 中 `luci-app-online-upgrade=y`；若包未启用则直接跳过，不留孤儿配置文件）。

### 正则推导逻辑

- **资产正则 `PATTERN`**：
  - X86 配置：`^${WRT_CONFIG}-${WRT_ARCH}-[0-9.]+-combined-efi\.img\.gz$`（`WRT_ARCH` 默认 `x86-64`；Legacy BIOS 用户可在 LuCI 把 `combined-efi` 改为 `combined`）
  - MTK 配置：`^${WRT_CONFIG}-${WRT_ARCH}-[0-9.]+-sysupgrade\.bin$`（`WRT_ARCH` 默认 `aarch64`）
- **Tag 规则**：
  - `TAG='latest'`
  - `BRANCH_RE` 将分支名中 `.` 转义为 `\.`
  - `tag_rule` = `^${WRT_CONFIG}-${WRT_INFO}-${BRANCH_RE}-`（若 `WRT_BRANCH` 为空则退化为 `^${WRT_CONFIG}-${WRT_INFO}-`）
- **自检**：写入 `files/etc/config/online-upgrade` 后断言 `option` 行数恰好为 `EXPECT_KEYS=11`，并用 `26.11.09` 构造样例文件名与样例 Tag 测试两条正则，任一失败即 `exit 1`。
- **为什么默认不写 `expected_sha256` 和旧配置项**：上游 `luci-app-online-upgrade` 的 `github.rs` 中 `find_sha256_in_text` 能从 Release 正文按资产名提取 SHA256，固化某一次的哈希会导致后续版本升级全部校验失败；`enabled` / `keep_config` / `last_upgrade_version` 在当前 Rust 与 rpcd 代码中均未被读取，故刻意省略。

### 版本标记注入与强校验

脚本同时写入 `files/etc/online-upgrade/firmware-version`，包含 `DEVICE`（此处为 `WRT_CONFIG`）、`ARCH`、`BUILD_TIME`、`BUILD_SEQ`、`VERSION`。`WRT-CORE` 随后会检查 5 个字段格式完整闭合且 `VERSION` 与 `WRT_DATE_DOT` 完全一致，确保插件端能拿到高置信度的固件版本依据。

---

## 9. 缓存与 Actions 清理机制

### `clean-old-releases.sh` 三种模式

| 参数 | 行为 | 调用方 |
| :--- | :--- | :--- |
| `--group-prefix <前缀> --keep-tag <本次Tag>` | 删除所有以该前缀开头的非草稿 Release（并二次删除对应远端 Tag ref），保留本次刚发布的 Tag | `WRT-CORE` 发布后自动调用 |
| `--keep-latest` | 按 Tag 去掉末尾 `-\d\d\.\d\d\.\d\d-\d\d\.\d\d\.\d\d` 时间戳后的字符串分组，每组按 `published_at` 降序保留最新一个 | `Auto-Clean` 手动触发且勾选 `keep_latest_per_device` |
| `--all` | 删除全部非草稿 Release 并尝试删除对应远端 Tag ref | `Auto-Clean` 手动触发且未勾选 `keep_latest_per_device` |

### `Auto-Clean` 与 `Cache-Clean` 的边界

- `Auto-Clean` **定时调度**（每天 05:00 CST）只执行 `clean-workflow-runs.sh --days 30` 清理 30 天前的历史运行记录，不碰 Release 与缓存。手动触发时才会按输入执行 Release 清理（见 README 的 `CAUTION` 提示）。
- `Cache-Clean` 在本仓库**仅支持手动触发**（无 `schedule`），通过 `mode` 选择 `keep-latest`（按缓存 key 前缀分组保留最新一份）或 `all`（全部清空）。一般只有在缓存损坏或官方缓存配额异常占用时才需要手动执行。

---

<div align="center">

[← 返回 README](../README.md) · [查看二次定制指南](customization.md) · [Releases](https://github.com/LianXia233/H5000M-CI-Qmodem/releases)

</div>
