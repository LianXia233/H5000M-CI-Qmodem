# 更新日志

## [2026-12-28] 在线固件门户视觉升级、移动端适配与内容校准

- 重构 `index.html`、`assets/styles.css` 与 `assets/app.js`：统一浅色毛玻璃设计体系、双栏首屏与选型速览、吸顶导航、阅读进度条、章节高亮、返回顶部与键盘可达性（`aria-pressed`、焦点态、ESC 关闭面板）。
- 壁纸资源完整保留：`window.WALLPAPERS` 两张原远程壁纸 URL 不变，仓库内置的 `assets/wallpaper.jpg` 原始字节未改动并作为「本地典藏壁纸」第三个选项接入面板；支持三档白底预设与模糊度/不透明度滑块实时同步、`localStorage` 偏好持久化与纯享壁纸模式（ESC 退出）。
- 下载中心增强：完整解析云端 Release（兼容 v2.7 `<架构>-<YY.MM.DD>` 与旧版 `YYYYMMDD` 命名），新增硬件卡跳转筛选、排序、搜索清空与一键重置、ACG2 / GHProxy / GitHub 直连三档下载源切换、复制文件名/直链/SHA256 与 X86 其余 5 种镜像折叠展开；加入会话缓存与刷新失败保留机制。
- 页面文案按仓库现状校准：三方案对比对齐 README 中 QModem Next / 经典 QModem / Modem Pro 差异；内置工具更正为 EasyTier 与 HomeProxy，多线热备更正为 `luci-app-h5000m-netmode`（基于路由 metric 的四模式主备切换），并明确 Modem Pro 不提供 X86 版本。
- 移动端适配 820 / 390 / 360px：加入长文本折行与窄屏防溢出保护、移动端固定定位壁纸面板；修复点击壁纸按钮内部图标不收起面板的问题。新增 `.nojekyll` 跳过 Jekyll 直接静态发布，`.gitattributes` 强制 HTML/CSS/JS 使用 LF 行尾。
- 同步更新 `README.md` 在线固件门户说明；已通过桌面与移动端 Playwright 交互回归及推送前脱敏检查。

## [2026-12-28] 修复 modem-pro 两个变体固件编译失败并消除 AirPi 工具链源码编译与静默丢包

### 根因（今日 `MTK-AUTO` run 52197396112）

- `immortalwrt/packages` 提交 `3a9f8b5d`（`rust: remove the Rust toolchain`，committer 时间 2026-12-20 16:16 UTC，在 12-21 成功构建 `50721442014` 之后、今日定时构建之前进入实际拉取的 `packages` master）删除了 `feeds/packages/lang/rust`（`rust/host`、`rust-package.mk`）。宿主 Rust 工具链改由主源码 `tools/rust` 提供（安装 `rustc`/`cargo` 到 `staging_dir/host/bin`，仅含宿主 std；目标 std 由 `libstd-rust` 单独构建）。
- 主源码顶层 `Makefile` 把 `staging_dir/host/bin` 放到 `PATH` 最前（`include/package.mk` 对包目标 `export PATH=$(TARGET_PATH_PKG)`），导致上游 `MODEM_PRO_HOST_RUST=1` 分支 `MODEMD/Compile` 里的裸 `cargo build` 命中 `staging_dir/host/bin/cargo`（rustc 在其 sysroot 中找不到 `aarch64-unknown-linux-musl` 的 `core`），报 `error[E0463]: can't find crate for core`（Exit 101），`H5000M-modem-pro` 与 `AP3000M-modem-pro` 均在 `Compile Firmware` 失败。其余 4 个 qmodem 变体不使用 modem-pro 包故正常。
- 同因的两个附带问题：
  - `Prebuild AirPi Rust Binary` 原先先执行 `make toolchain/install`，由于 `tools/Makefile` 把 `rust` 纳入 `CONFIG_USE_RUST_TOOLCHAIN=y` 的默认工具集，连带从源码编译 `tools/rust`（本次在 AP3000M-modem-pro 上从 01:12 跑到 02:51，浪费约 1 小时 40 分钟）。
  - `luci-app-airpi-fancontrol` Makefile 在注入 `AIRPI_PREBUILT` 前无条件 `include` 已不存在的 `rust-package.mk`，使 `make` 元数据扫描解析失败，包被静默丢弃（今日 `make download` 列表与固件插件列表中均无 `airpi`）。

### 修复与验证

- `Scripts/Packages.sh` 与新增 `Scripts/modem-pro-rustup-build.sh`：
  - 为 `modem-pro` feed 的 `Makefile` 注入 `MODEM_PRO_RUSTUP_HOOK`：替换 `MODEM_PRO_HOST_RUST=1` 分支的 `MODEMD/Compile`，宏只执行一行 `sh "$(CURDIR)/modem-pro-rustup-build.sh" ...`（传入 `PKG_BUILD_DIR`、`MODEM_PRO_RUST_TARGET`、`MODEM_PRO_CARGO_TARGET_DIR`、版本号、`PKG_INSTALL_DIR`、`TARGET_CC_NOCACHE`、`firstword $(TARGET_AR)`），宏内不写任何 `$$` shell 变量；同时把 `Scripts/modem-pro-rustup-build.sh` 复制到 feed 包目录并 `chmod 0755`（缺失则报错退出）。带幂等检查与 `define MODEMD/Compile ... endef` 唯一匹配断言，写文件强制 LF。
  - `modem-pro-rustup-build.sh`（POSIX sh）负责实际交叉编译：通过 `MODEM_PRO_RUSTUP`（由工作流预检步骤写入 `GITHUB_ENV` 的 `command -v rustup` 绝对路径）执行 `rustup which cargo` / `rustup which rustc` 获取配套真实二进制并显式传 `RUSTC`；按 `rustc -vV` 的 `host` 三元组取 `<sysroot>/lib/rustlib/<host>/bin/rust-lld` 作为链接器（自包含 musl 静态链接）；用 `CC_aarch64_unknown_linux_musl` / `AR_aarch64_unknown_linux_musl` 编译 `ring` 的 C 代码；校验产出二进制存在且可执行后安装到 `PKG_INSTALL_DIR/bin/modemd`。
  - **第二轮修正原因（首轮验证 run 52231757905 / job 161521051683）**：首轮内联在 `MODEMD/Compile` 里的 `$$VAR` 被 buildroot 的 `$(eval $(call ...))` 定义目标 + 执行时配方展开共**两次** make 展开吃掉首字母（日志实测 `RUSTUP_BIN` 变成 `USTUP_BIN`、`$HOME` 变成 `OME/.cargo/bin`、`CARGO_BIN` 变成 `ARGO_BIN`），导致 `AP3000M-modem-pro` 在 `modem-pro` 编译时报 `找不到 rustup (USTUP_BIN)`。本地此前 harness 直接调用 `$(call MODEMD/Compile)` 少模拟了 buildroot 的 `$(eval ...)` 层所以未暴露；改为外部脚本 + 宏内仅传 make 变量后彻底消除该转义依赖。
  - 为 `luci-app-airpi-fancontrol/Makefile` 中的 `PKG_BUILD_DEPENDS:=rust/host` 和 `include .../rust-package.mk` 加 `$(wildcard ...)` 文件存在守卫，保证无 `lang/rust` 时包仍被正常扫描、选中与下载。
- `.github/workflows/WRT-CORE.yml`：
  - `Prebuild AirPi Rust Binary (AP3000M)` 移除 `make toolchain/install` 与交叉 gcc 查找，改用 rustup `aarch64-unknown-linux-musl` target + `rust-lld` 绝对路径直接编译零依赖 `airpi-fanctl`；更新注释与回退告警文案以反映 `lang/rust` 已移除的事实（保留子 shell `set +e` 回退清理与撤销注入兜底逻辑）。
  - `Setup Host Rust Toolchain (Modem-Pro)` 新增预检：解析 `cargo`/`rustc`/`rust-lld` 绝对路径并写入 `MODEM_PRO_RUSTUP` 到 `GITHUB_ENV`，现场编译临时 `fn main(){}` 并断言产出 `ARM aarch64` 静态 ELF（秒级 fail-fast）。
- `Scripts/inject_airpi_prebuilt.py`：写文件显式 `newline='\n'`，更新过时 docstring。
- 本地与首轮 CI 实测验证：
  - 首轮 CI（run `52231757905`）已确认：AirPi 预编译不再执行 `make toolchain/install`，约 6 秒完成；`luci-app-airpi-fancontrol` 进入 `make download` 并编译成功；`Setup Host Rust Toolchain (Modem-Pro)` 预检通过；不依赖 modem-pro 的 `H5000M-qmodem`、`H5000M-qmodem-next`、`AP3000M-qmodem-next` 完整编译并发布成功。
  - 第二轮本地验证改用与 buildroot 同构的 `$(eval $(call ...))` + `Build/Compile` 两层展开 harness（真实执行 `Packages.sh` 的 feed 构建与 Python 注入片段，并从 feed 目录调用 `$(CURDIR)` 下脚本）：`e8995bf` 旧宏在该夹具下精确复现 `USTUP_BIN` 失败；新宏 `make -n` 展开无任何残留 `$` 变量，在 `PATH` 最前放置会 `exit 99` 的假 `cargo`/`rustc` 且不含 `rust-lld` 的环境下强制重编 `modemd`（45s）产出静态 `ARM aarch64` ELF（`readelf` 无 `INTERP`）并安装到 `PKG_INSTALL_DIR/bin/modemd`。AirPi Makefile 守卫与预编译注入逻辑保持首轮已验证实现不变。所有改动的 shell（含 `shellcheck`）、内嵌 Python、YAML `run` 块均通过 `bash -n` / `sh -n` / `ast.parse` 检查，新增脚本为 LF 行尾。
- 同步更新 `README.md` 与 `docs/build-system.md`。

## [2026-12-25] 文档体系重构：README 视觉升级、现状校准与固件门户解析修复

### 文档与视觉

- 全新设计仓库专属矢量横幅 `docs/assets/readme-banner.svg`（深靛蓝紫渐变 + 5G 模组三方案拓扑插画）。
- 重构 `README.md`：双排徽章与显式锚点导航、高信息密度对比表格、GitHub 风格提示块与折叠面板、常见问题 FAQ 及姊妹仓库生态互链。
- 新增专题文档：`docs/build-system.md`（配置驱动架构、`ci_config.py`、Feed 隔离、Rust 预编译与 OTA 规则）与 `docs/customization.md`（Fork 上线、自定义包与默认参数、本地构建参考）。
- 同步更新 GitHub 仓库 About 描述与 Topics（修正「每日自动构建」过时描述为每周一定时构建，补充 Modem Pro 路线说明）。

### 事实校准（仅文档与静态展示修正，不改变编译逻辑）

- 许可证徽章与页脚由旧 README 误写的 GPL-3.0 更正为仓库实际 LICENSE 的 **MIT**。
- 校准 v2.7 产物命名 `<配置>-<架构>-<YY.MM.DD>-<类型>.<ext>` 与 OTA 规则（`tag='latest'` + 独立 `tag_rule`、`firmware_pattern` 带架构段、11 个 UCI 键及 `firmware-version` 标记文件），并提供旧固件免下载 SSH 修改示例。
- 校准手动 `WRT-BUILD` 参数细节（`SOURCE` 下拉默认 `immortalwrt/immortalwrt`、X86 `pin_source` 自动回退、`TEST` 默认 `false`、第三源码 `chasey-dev/25.12`）及 `WRT-CORE` 仅支持 `workflow_call`、`Cache-Clean` 仅手动、`Auto-Clean` 手动默认值清空风险。
- 校准 AP3000M EEPROM 脚本真实逻辑（检测分区前 4 字节芯片标识 `81 79 00 00` 决定是否写入、MAC 末 3 字节进位派生、`radio1` 频宽随 `WIFI_5G_WIDTH` 构建期注入）。

### 在线固件门户（`index.html` / `assets/app.js`）

- 修复 `assets/app.js` 的 `parseAssetName` 无法识别带架构段与点分日期的新版固件资产名的问题（此前导致卡片不显示编译日期与配置名、按配置名搜索失效），现同时兼容 v2.7 与旧 `YYYYMMDD` 命名。
- 修正门户中 X86 推荐镜像名（UEFI 用 `*-combined-efi.img.gz`、Legacy BIOS 用 `*-combined.img.gz`）、手动 `WRT-BUILD` 参数说明（去除「填写后台 IP 或 Wi-Fi 参数」的错误描述）及硬件矩阵区的源码分支说明。

## [2026-12-17] CI 配置解耦与规范化；固件默认北京时间 + 指定三台 NTP

### 配置解耦

- 新增 `.github/ci-config.json` 作为唯一 CI 配置来源：构建矩阵、源码仓库→分支映射、
  机型显示名 / 架构 / 模组变体、默认时区与 NTP 列表全部集中在此；
  `MTK-AUTO` / `OWRT-ALL` 通过新增的 `matrix` 作业调用 `.github/scripts/ci_config.py`
  生成矩阵，`WRT-BUILD` 的 resolve 作业用同一脚本校验并解析目标，
  新增机型 / 调整默认源码只需改配置文件，不再改多处 YAML。
- `WRT-CORE.yml` 去掉机型 `case` 硬编码，`WRT_ARCH` / `WRT_MODEL` / `WRT_VARIANT` /
  `WRT_INFO` 统一由 `ci_config.py resolve --format env` 输出。
- 内联 shell 抽取到 `.github/scripts/`（与 `OpenWRT-CI-H5000M` 仓库同构、可独立测试）：
  `load-defaults.sh`、`setup-build-env.sh`、`select-apt-mirror.sh`、`update-feeds.sh`、
  `package-firmware.sh`、`clean-old-releases.sh`、`clean-workflow-runs.sh`、`cache-clean.sh`、
  `ci_config.py`；`WRT-CORE` / `Auto-Clean` / `Cache-Clean` 变为薄编排。
- 工作流规范化：统一 `permissions`（`contents: write` + `actions: write`）、顶层
  `env.TZ: Asia/Shanghai`、`concurrency`、步骤命名；`Cache-Clean` 增加
  `keep-latest`（默认，每个前缀保留最新一份）/ `all`（彻底清空）两种模式。
- `Config/OWRT-DEFAULT.txt` 新增 `WRT_NTP_SERVERS` 配置项。

### 固件默认时区与 NTP（产物名与 Release 标签保持不变）

- 新增 `Scripts/patch-system-defaults.py`：改写 base-files `bin/config_generate` 的
  `generate_static_system()`，强制 `timezone='CST-8'`、`zonename='Asia/Shanghai'`，
  并将 `system.ntp.server` 默认列表替换为 `ntp.tencent.com` / `time.cloudflare.com` /
  `ntp.aliyun.com` 三台（上游默认的其它 NTP 全部删除）；同时屏蔽 board.json 的
  timezone / ntpserver 二次覆盖。脚本幂等、带语法检查与残留自检，上游结构变化即失败。
- `Scripts/Settings.sh` 改用该脚本替代原先仅匹配 `GMT0`/`UTC` 的两条 sed
  （旧逻辑在 owrt 分支已是 CST-8 时不生效且无校验）。
- `Scripts/OnlineUpgradePreset.sh` 的 `TZ=UTC-8` 统一写作 `TZ=Asia/Shanghai`（输出等价）。

### CI 失败修复

- `WRT-CORE.yml` 的「初始化构建变量」不再用 `eval` 执行 `ci_config.py resolve --format env`
  的输出：模型名含空格、括号或中文时会被 shell 当作命令或语法解析（如 `x86 通用平台`
  触发 `command not found`、`Hiveton H5000M (MT5700M)` 触发 syntax error）；改为按
  `KEY=VALUE` 逐行校验白名单后安全赋值并原样写入 `GITHUB_ENV`。

### CI 失败修复（配置漂移）

- `Config/GENERAL.txt` 移除 `CONFIG_PACKAGE_proto-bonding=y`：上游 `immortalwrt` 主树与
  packages feed 已无 `proto-bonding` 包，`defconfig` 会静默丢弃，导致
  `check_defconfig.py` 断言失败。

## [2026-12-07] 无线默认值注入加固：执行顺序 / 幽灵 section / 幂等 / 编译期校验

### 背景

本仓库的无线注入已比同族仓库完善（有 `files/etc/uci-defaults` 兜底、
`mtwifi-cfg` 分支、`+ccmp` 口径、`*_WIFI7` 世代分支），实测确实能生效，
但仍留有四处会「静默出错」的隐患：

- `files/etc/uci-defaults/10-wifi-defaults` 的 `10-` 前缀排在
  `99-ap3000m-eeprom` **之前**，后者会把 radio1 钉成
  `band=5g / channel=36 / htmode=HE160`，于是 `Config/OWRT-DEFAULT.txt`
  里配的 5G 频宽在 AP3000M 上被反向覆盖。同理它也排在 `10-wifi-detect`
  之前（字典序 `defaults` < `detect`），配置尚未生成时会静默 `exit 0`。
- 注入脚本固定遍历 `radio0 radio1` / `default_radio0 default_radio1`：
  - 机型 section 名不是这四种时（`radio2` / `default_radio2`）会漏注入；
  - X86 上 `/etc/config/wireless` 存在但没有 radio，`uci set` 会**凭空造出
    幽灵 wifi-device section**。
- 源码级 `s/ssid='.*'/…/` / `s/key='.*'/…/` / `s/encryption='none'/…/`
  对 `VIKINGYFY/immortalwrt@owrt`（`H5000M-modem-pro` / `AP3000M-modem-pro`
  正好用它）全部匹配不到，而 `sed -i` 匹配 0 处仍返回 0 —— 死代码且无告警。
  其中 `encryption='none'` 这条对 `immortalwrt@master` 也不命中（原文是
  `encryption = 'none';` 变量赋值，不是 uci 命令行字面量）。
- 无参数校验、无幂等标记、无编译期断言：配错值只会得到「编译全绿但 Wi-Fi
  连不上」，且每次 sysupgrade 都会把用户改过的 SSID 重置回默认值。

### 改动

- `Scripts/Settings.sh`：
  - 注入脚本改名 `10-wifi-defaults` → **`99zz-wifi-defaults`**，保证排在
    `99-ap3000m-eeprom` 与目标板 `wifi-detect` 之后。
  - 遍历改为按 `uci show wireless` 里**实际存在**的 `wifi-device` /
    `wifi-iface`（仅 `mode=ap`），section 名不同不再漏注入，X86 不再造幽灵
    section；6GHz 跳过（regdom 与 320MHz 需单独规划）。
  - 增加 `/etc/wireless-factory-defaults` 签名标记实现幂等：默认值不变时不
    覆盖用户在 LuCI 里的修改，改了 `Config/OWRT-DEFAULT.txt` 才重新种子。
  - 去掉 `/etc/config/wireless` 硬路径检查（`uci show wireless` 已能判定），
    少一个静默退出分支。
  - 新增 `sed_verify()`：每次源码替换前后比对 cksum，未命中给 `::warning::`；
    目标值与上游默认值相同时跳过替换（否则会被误判为「未命中」）。
  - 源码级频宽注入补齐（原先只做 SSID / 密码 / 加密 / 国家码，频宽全靠
    uci-defaults）。
  - 新增**编译期参数校验**：SSID 1–32 字节且无控制字符、密码 8–63 位可打印
    ASCII、地区码 2 位大写、加密方式与频宽白名单；违反即 `::error::` 终止。
  - `WIFI_*` 变量归一化**提前到任何 sed / 模板生成之前**：原先为空时
    `sed` 会写出 `width = ;` 这类空值，比不注入更糟。
  - 若上游提供 `router-tool` preset 接口，额外生成
    `files/etc/config/router-tool`（上游原生 build-time 入口）。
- 新增 `Scripts/VerifyWireless.sh`：编译前校验注入产物（脚本存在 / 可执行 /
  `sh -n` 语法 / 变量齐全 / **必须排在 `99-ap3000m-eeprom` 之后** / 幂等标记 /
  不得再硬编码 `radio0 radio1` / `router-tool` 的 section 名与类型 /
  复刻上游的 SSID 与 key 校验正则）。
- `.github/workflows/WRT-CORE.yml`：在 `Custom Settings`（含 defconfig）之后、
  `Verify Config (Defconfig Assertions)` 之前新增 `Verify Wireless Defaults` 步骤。

### 验证

- 双源实测：`immortalwrt@master`（legacy 模板）下 `ssid='` / `key='` /
  `country='` / 频宽均命中；`VIKINGYFY@owrt`（对象字面量）下正确跳过并告警，
  由 uci-defaults 兜底。`encryption='none'` 在两种源上均不命中，已按预期降级。
- 设备端模拟（mock `uci`）四用例：
  1. 正常双频：`OWRT-2.4G` / `OWRT-5.2G` → `MyAP`，`US` → `CN`，
     `HE20`/`HE80` → `EHT40`/`EHT160`，`psk2+ccmp` → `psk-mixed`；
  2. X86 空 `wireless`：执行后文件仍为 0 行（无幽灵 section）；
  3. 幂等：签名一致时用户改的 SSID 与国家码保持不变；
  4. 重种子：签名变更后恢复为配置值。
- 反向测试：地区码小写、密码过短、加密方式非法、`WIFI_*` 为空等场景
  均在编译期被拦截或正确归一，源码不再出现空值。
- 全部改动文件为 LF；`bash -n` 与 YAML 解析通过。

### 已知限制

- SSID 与密码不允许包含 `'` 与 `\`（uci 与生成的 shell 片段均以单引号包裹）。
- 改完 `Config/OWRT-DEFAULT.txt` 后若走 **sysupgrade** 升级，需删除
  `/etc/wireless-factory-defaults` 才会重新应用；全新刷机自动生效。

## [2026-12-06] 自动编译调度改为每周一：北京时间周一 05:00

### 背景

- 原 `MTK-AUTO` 与 `OWRT-ALL` 每日 UTC 21:00（北京时间次日 05:00）触发自动编译。
- 改为每周一次，固定在北京时间周一 05:00。

### 改动

- `.github/workflows/MTK-AUTO.yml`、`.github/workflows/OWRT-ALL.yml`：定时 cron 由
  `0 21 * * *` 改为 `0 21 * * 0`（UTC 周日 21:00 = 北京时间周一 05:00），
  保留手动 `workflow_dispatch`。
- `Auto-Clean.yml` 清理任务频率不变：仍每日轮换 30 天以前的 Actions 日志，
  与编译调度解耦；Release 清理仍由 `WRT-CORE` 在固件发布成功后执行。
- `README.md`、`index.html`：编译频率描述由"每日 05:00 (CST)"同步更新为
  "每周一 05:00 (CST)"；历史流程注释保留原文。

### 验证

- 工作流 YAML 解析通过，时区换算核对无误（UTC 周日 21:00 + 8h = 北京时间周一 05:00）；
- 敏感信息扫描无命中。

## [2026-11-21] CI 下载接入 FluxDown：init 脚本改为分段/单连接可回退下载

### 背景

- `init_build_environment.sh` 之前用 curl 单连接下载；上游在境内网络下偶发挂起或返回
  截断内容，落盘后的字节数校验只能事后兜底。

### 改动

- 新增 `.github/actions/fluxdown-download/action.yml`（FluxDown CLI 0.6.8 composite
  action，原样落地）：checksum 驱动解析、Range 探测分段、16 段/单连接回退、
  size + digest 缓存校验、可选解压。
- `.github/workflows/WRT-CORE.yml`：`init_build_environment.sh` 改由上述 action 下载到
  `/tmp`；初始化步骤删除 curl 下载分支，只保留文件字节数复核与执行重试。
- 新增 `.github/scripts/install-rustup.sh`：三处 rustup 安装点统一调用；rustup-init 由
  FluxDown 分段下载（摘要取自官方 `.sha256` 清单），替代 `curl | sh`。
- `README.md`：补充 CI 下载策略与 action 目录说明。

### 验证

- FluxDown 0.6.8 在沙箱内完成安装、sha256 校验与实际下载；
- 工作流 YAML 解析与内嵌 shell `bash -n` 通过；
- 敏感信息扫描无命中。

## [2026-11-21] 编译与清理顺序反转：先发布新固件，成功后再清理旧 Releases

### 背景

- 旧流程是 `Auto-Clean` 每天 05:00（CST）先清空全部 Releases，再通过 `workflow_run`
  触发 `MTK-AUTO` / `OWRT-ALL` 编译。
- `MTK-AUTO` 与 `OWRT-ALL` 共 8 个配置并行构建，整体耗时较长；期间 Releases 为空，
  当天任一配置失败都可能让历史固件提前消失。

### 改动

- `.github/workflows/MTK-AUTO.yml`、`.github/workflows/OWRT-ALL.yml`：触发方式由
  `workflow_run`（`Auto-Clean` 完成后）改为每日 `schedule: 0 21 * * *`（05:00 CST）
  直接触发，保留手动 `workflow_dispatch`。
- `.github/workflows/WRT-CORE.yml`：在 `Release Firmware` 之后新增
  `Clean Old Releases` 步骤——仅当本次发布成功后，按
  `<配置>-<源码owner>-<分支>-` 前缀删除同配置历史 Release 与 Tag，本次 Tag 始终保留；
  步骤带 `continue-on-error`，清理 API 抖动不会把已成功的编译标红。
- `.github/workflows/Auto-Clean.yml`：定时任务只清理 30 天以前的 Actions 运行记录，
  不再删除 Releases；手动触发新增 `clean_releases` 开关，并可选择每个机型保留最新一个。
- `README.md`、`index.html`：同步更新工作流调度机制与「先编译发布、后清理旧版」的说明。

### 效果

- 编译或发布失败时，该配置的上一版固件原样保留，可随时回滚；
- 新固件成功发布后才清理旧版本，Releases 页面不再出现长时间空窗。

## [2026-11-17] 修复产物架构段自检误判，Package Firmware 全红

### 背景

今天（11-17）定时批次 `OWRT-ALL`（44009565892）与 `MTK-AUTO`（44009565891）共 4 个作业
在「Compile Firmware」全部成功后，倒在最后一步「Package Firmware」，注解分别为：

```text
##[error]产物架构段 [x86] 与 WRT_ARCH [x86-64] 不一致（文件=X86-qmodem-x86-64-26.11.17-combined.vmdk）
##[error]产物架构段 [next] 与 WRT_ARCH [x86-64] 不一致（文件=X86-qmodem-next-x86-64-26.11.17-combined.vmdk）
##[error]产物架构段 [next] 与 WRT_ARCH [aarch64] 不一致（文件=H5000M-qmodem-next-aarch64-26.11.17-sysupgrade.bin）
##[error]产物架构段 [modem] 与 WRT_ARCH [aarch64] 不一致（文件=H5000M-modem-pro-aarch64-26.11.17-sysupgrade.bin）
```

根因是 11-17 00:55 提交 `654f642` 新增的架构自检用了 `cut -d '-' -f 3` 取「第 3 段」，
而新命名 `<机型>-<变体>-<架构>-<YY.MM.DD>-<类型>` 里前两段都可能自带连字符：

- 架构段 `x86-64` 自带连字符 → 只剩 `x86`；
- 机型名 `X86-qmodem-next` / `H5000M-modem-pro` 自带连字符 → 第 3 段被挤成 `next` / `modem`。

只要声明架构是 `x86-64`，或机型名超过两个词，自检就必然误报，与产物无关。

### 改动

- `.github/workflows/WRT-CORE.yml`：架构段自检不再按位置切分，改为按已知前后缀精确剥离——
  先去掉 `<WRT_CONFIG>-` 前缀，再截到 `-<WRT_DATE_DOT>-` 之前，然后与 `WRT_ARCH` 比对。
  连字符数量不再影响结果：`x86` / `x86-64` / `aarch64`、两段式与三段式机型名全部覆盖，
  架构段真被篡改时依然报错退出。

### 验证

- 本地用例：`X86-qmodem`、`X86-qmodem-next`（`x86-64`）、`H5000M-qmodem`、`H5000M-qmodem-next`、
  `H5000M-modem-pro`、`AP3000M-qmodem-next`（`aarch64`）全部解析正确，错配用例仍被拦截。
- 真机：`OWRT-ALL` 手动批次 44016496633 整体 success（`X86-qmodem`、`X86-qmodem-next` 打包通过）；
  `MTK-AUTO` 手动批次 44016653835 中此前失败的两个作业 `H5000M-qmodem-next`、`H5000M-modem-pro`
  打包通过。

## [2026-11-17] 固件版本标记扩展为结构化多字段

### 改动

- `Scripts/OnlineUpgradePreset.sh`：`firmware-version` 从单行版本号升级为 shell key=value 五字段——`DEVICE`（机型）/`ARCH`（架构）/`BUILD_TIME`（ISO8601 秒+时区）/`BUILD_SEQ`（`seq-<run_id>`，全局唯一、重跑不变、并发不冲突）/`VERSION`（版本）。字段缺失时按约定回退、不阻断；VERSION 缺失则现算 YY.MM.DD。写入后自检字段闭合。
- `.github/workflows/WRT-CORE.yml`：编译前校验五个字段齐全且 VERSION 等于本次编译日期。
- 插件 2.6.13 只从 VERSION 取版本，其余字段进判定依据展示，完全兼容旧单行格式。

## [2026-11-17] CI 自动注入固件版本标记，消除在线升级「判定依据较弱」

### 改动

- `Scripts/OnlineUpgradePreset.sh`：构建期自动写 `./files/etc/online-upgrade/firmware-version`，内容为本次编译日期 `WRT_DATE_DOT`（`YY.MM.DD`，与 tag/资产同源），随固件刷新、每天自动升版；写入后自检内容一致。
- `Scripts/Settings.sh`：调用 preset 增加 `|| exit 1`，注入失败即阻断构建。
- `.github/workflows/WRT-CORE.yml`：编译前校验标记文件存在且内容等于 `WRT_DATE_DOT`，否则红掉。
- 根因：此前只生成 UCI 预设、从未写固件版本标记，插件只能靠构建时间/过期锚点推断，恒显「判定依据较弱」。

## [2026-11-17] 三仓库统一在线升级规则：独立 tag_rule + 统一产物命名

### 改动

- `Scripts/OnlineUpgradePreset.sh`：`tag=latest` + 独立 `tag_rule=^<WRT_CONFIG>-<INFO>-<BRANCH>-`；产物正则改为 `<WRT_CONFIG>-<架构>-<YY.MM.DD>-<类型>`，兼容新旧日期格式；自检键数 10 → 11。
- `.github/workflows/WRT-CORE.yml`：新增 `WRT_ARCH`（X86 → x86-64，其余 → aarch64）与点分日期 `WRT_DATE_DOT`；打包统一为 `<WRT_CONFIG>-<架构>-<YY.MM.DD>-<类型>.<ext>`，并加架构段自检。

## [2026-11-15] 修复官方源 firewall4 源码升级导致 Compile Firmware 全红

### 背景

今天（11-15）定时批次中 `OWRT-ALL#143` 与 `MTK-AUTO#164` 共 6 个基于
`immortalwrt/immortalwrt:master` 的作业在「Compile Firmware」跑 50~60 分钟后失败，
Checks 注解一致指向：

```text
make[3]: *** [Makefile:60: build_dir/.../firewall4-2026.11.08~3722eadc/.prepared_*] Error 1
make[2]: *** [package/Makefile:255: package/network/config/firewall4/compile] Error 1
```

官方源 11-14 03:42 UTC 合并 `a4ba8240d`（Merge Official Source）把 firewall4 源码包
从 `2026-10-29~e6f600c4` 升级到 `2026-11-08~3722eadc`，但随源码带的
`001-firewall4-add-support-for-fullcone-nat.patch` 未同步刷新：新版
`root/etc/config/firewall` 删掉了两行注释，而补丁第一个 hunk 是纯新增，prepare
阶段 `Hunk #1 FAILED at 5`。两个 `VIKINGYFY/immortalwrt:owrt` 的 modem-pro 作业
正常，印证是官方源独有的漂移。11-14 手动批次全绿是因为跑在合并之前。

### 改动

- 新增 `Scripts/patches/firewall4/001-firewall4-add-support-for-fullcone-nat.patch`：
  以 `diff -u` 重新生成首个 hunk 的上下文（其余 hunk 与上游当前补丁逐字一致），
  增删内容一字未改；对 `firewall4-2026.11.08~3722eadc` 的 `patch --dry-run` 与
  实际应用均通过，fullcone 四个选项仍落在 `config defaults` 段内。
- `.github/workflows/WRT-CORE.yml`：`Update Feeds` 步骤末尾加入带版本守卫的覆盖逻辑，
  仅当 `WRT_SOURCE=immortalwrt/immortalwrt` 且 `PKG_SOURCE_VERSION` 命中
  `3722eadc…` 时替换同名补丁；上游再升级即自动让位（吸取 10-31 固定旧快照反向
  破坏的教训）。

### 兼容性

- 只影响官方源且源码版本命中时；fork 源（modem-pro）与其余机型行为不变。
- 未改动编译参数、缓存策略与产物命名；下一次上游刷新补丁后本 workaround 自动失效。


## [2026-11-14] CI：全面适配 Ubuntu 26.04 runner

### 背景

GitHub 自 2026-10-19 起把 `ubuntu-latest` 滚动迁移到 Ubuntu 26.04（预计 11-19 完成）。
上游 `init_build_environment.sh` 的 `check_system()` 代号白名单只到 `noble`，
26.04（`resolute`）会直接报 `[ERROR] Unsupported OS, use Ubuntu 20.04 instead.`
并退出，导致全部编译作业停在初始化阶段。

### 改动

- 全部 `runs-on` 统一显式指定 `ubuntu-26.04`：迁移期内 `ubuntu-latest` 仍可能落到
  24.04，显式标签才能保证三个仓库行为一致。
- 新增 `.github/scripts/patch-init-env.py`：下载上游脚本后注入兼容补丁，把脚本内
  `VERSION_CODENAME` 由 `resolute` 映射为 `noble`，复用上游已验证的 GCC 13 /
  LLVM 23 / noble PPA 参数集；主 apt 源仍使用 runner 的 26.04 原生配置。
  补丁幂等，上游原生支持 26.04 后自动跳过。
- apt 镜像探测的代号兜底由 `noble` 改为 `resolute`。
- 取代上一条「临时固定 24.04」的方案：不再回避迁移，改为正面适配 26.04。

## [2026-11-14] CI：固定 runner 为 Ubuntu 24.04，修复 ubuntu-latest 迁移至 26.04 后的构建失败

### 背景

2026-11-14 的 `MTK-AUTO`（run 43538890288）与 `OWRT-ALL`（run 43538890447）
全部 8 个矩阵作业都在 `Initialization Environment` 阶段失败。日志显示：

```text
[INFO] Checking system info...
[ERROR] Unsupported OS, use Ubuntu 20.04 instead.
```

`ubuntu-latest` 自 2026-10-19 起迁移到 Ubuntu 26.04，而上游
`init_build_environment.sh` 的 `check_system()` 只识别到 `noble`（24.04），
遇到 26.04 的 codename 直接 `exit 1`。两次重试均在同一处失败，构建无法进入
源码克隆与编译阶段。

### 改动

- `.github/workflows/` 4 处 `runs-on: ubuntu-latest` → `ubuntu-24.04`：
  `WRT-CORE.yml`（编译核心）、`WRT-BUILD.yml`（resolve）、
  `Auto-Clean.yml`、`Cache-Clean.yml`。
- 固定到上游脚本明确支持的 noble，避免 `ubuntu-latest` 后续再次漂移；
  后续上游支持新版本时再同步调整。
- `README.md` 工作流矩阵补充固定 runner 版本的说明。

### 生效范围

仅调整 CI 运行环境，源码、配置、产物命名与 Release 流程均未改动；
缓存键不含 runner 版本，已有工具链与下载缓存仍可复用。

## [2026-11-12] CI：GitHub Actions 统一升级至 Node 24 运行时

### 背景

`actions/checkout@v4` 一类引用仍声明 `node20`。GitHub 已于 2026-09-23 从托管 runner 移除 Node 20 运行时，仍声明 `node20` 的 action 会被强制跑在 Node 24 上并打印 `Node.js 20 is deprecated` 告警，属于未验证状态；本次按各 action 的 `action.yml` 逐一核对 `runs.using` 后统一升级。

### 改动

- `.github/workflows/Auto-Clean.yml`、`Cache-Clean.yml`、`WRT-CORE.yml` 共 7 处 `uses:` 升级：
  `actions/checkout@v5` → `v7`、`actions/cache/restore@v5` / `cache/save@v5` → `v6`。
- **仅改 CI 配置**：项目源码、`node-version` / `python-version` / `go-version` 等工具链版本、产物命名与 Release 流程均未改动。告警指的是 action 自身声明的运行时，不是项目构建所用的 Node 版本。
- 升级后全仓复扫 59 个工作流/Action 文件：`node20` / `node16` / `node12` 引用残留为 0，所有 YAML 均可解析。

## [2026-11-10] 优化 luci-app-online-upgrade 适配与落地页资产识别

### 背景

逐行核对上游 v2 Rust 后端后确认三点：`firmware_pattern` 命中后走
`evaluate_with_rule`，新命名的资产不会被判架构冲突（上轮改名未破坏 OTA）；
但 SHA256 校验上游依次找 `expected_sha256` 配置 → `sha256sums` / `<固件>.sha256`
资产 → Release 正文，而 CI 一直删除 `sha256sums`、正文也没有哈希，结果
`hash_source=none`，只记录本地 SHA256 **不比对**；此外 `tag` 正则只锚定到 owner，
未来换分支会跨分支取最新。

### 改动

- `WRT-CORE.yml`：Package Firmware 自检后计算 `upload/` 内每个固件的
  `sha256sum`，以 `$GITHUB_ENV` heredoc 写入 `WRT_SHA256_TABLE` 并追加到
  Release body，上游 `find_sha256_in_text` 按资产名自动取到，启用真实校验，
  **不新增任何资产**；
- `Scripts/OnlineUpgradePreset.sh`：`repo` 统一为 `H5000M-CI-Qmodem`；
  `tag` 正则加锚定分支（分支名中的 `.` 转义），新增 `repo` / `tag` /
  `firmware_pattern` 与示例产物、示例标签的正则命中自检；
- `index.html`：按资产名反推机型 / 变体 / 编译日期（标签关键字仅兜底）、
  主固件按白名单精确选取、X86 的 VMDK / ISO 区分 UEFI 与 BIOS、卡片展示编译日期、
  `per_page=100`、搜索纳入扩展资产与日期；移除 2026-10-18 全 404 的内置兜底数据，
  改为加载态、「云端不可用」提示与重试按钮；
- `README.md`：补充 OTA 校验来源、三段 tag 锚定与版本解析限制说明。

### 生效范围

现有 8 个 Release 的正文已通过 API 补齐 SHA256（直接取用资产 `digest`，未下载
固件、未改动任何已发布资产）；下次构建起由 CI 自动生成。标签格式与产物命名
均未改动，设备端 `firmware_pattern` 仍可命中；已知限制是上游版本解析会回退到
标签并把末尾 `HH.MM.SS` 当版本，本次按约定不改标签格式。

---

## [2026-11-10] 过滤 CI 非固件文件，Release 只保留完整固件

### 背景

`Package Firmware` 旧逻辑是「先全搬、再删小的」黑名单：`bin/targets` 里的文件
被兜底命令无差别搬进 `upload/`，再用 `find ./upload/ -iname "*.bin" -size -2M -delete`
按体积删小 bin，最后 `files: ./wrt/upload/*.*` 把带点的文件全部发布。

8 个 Release 共 42 个资产里，24 个不是可直接刷写的完整固件；且「小 = 非固件」
双向不可靠 —— 大体积引导辅助 bin 会漏网，小体积合法固件又会被误删。

### 改动

- 按 `IMG_SLUG` 白名单（`sysupgrade` / `factory` / `combined` / `combined-efi` /
  `image` / `image-efi`）精确挑选，非白名单文件留在 `bin/targets` 随 `make clean` 回收；
- 删除 `.config` 拷贝、兜底无差别搬运与 `<2MB` 体积过滤；
- 新增发布前自检：`upload/` 非空且每个文件命中固件文件名白名单，否则 `exit 1`；
- `softprops/action-gh-release` 的 `files` 改为显式白名单 glob，作为第二道闸门；
- `WRT_KVER` / `WRT_LIST` 仍在删除 manifest 前写入 `GITHUB_ENV`，Release 描述不受影响；
- 落地页移除 `Config` 类展示与内置兜底数据里的旧 Config 链接。

### 生效范围

现有 8 个 Release 的 24 个非固件资产已通过 API 删除，保留 18 个完整固件。
删除后旧下载直链立即失效；`firmware_pattern` 锚定的 `*-sysupgrade.bin` /
`*-combined-efi.img.gz` 未受影响，设备端 OTA 无需改动。

> 上一版（统一产物命名）条目中列出的 `*.manifest` / `*.config.txt` 命名示例
> 自此不再产出，仅作为历史记录保留。

---

## [2026-11-10] 统一 Release 产物命名：机型-模组插件-编译日期

### 背景

`WRT-CORE.yml` 的 `Package Firmware` 此前按

```bash
NEW_FILE="$NAME"-"$WRT_INFO"-"$WRT_BRANCH"-"$WRT_WIFI"-"$WRT_DATE"."$EXT"
```

拼接文件名，`$NAME` 是 OpenWrt 构建原始产物名（平台 / 子目标 / 设备 / 镜像类型），
**完全不含 `WRT_CONFIG`**。于是同机型三套变体的固件名只差末尾时间戳与源码 owner：

| 变体 | 旧产物名（节选） |
| :--- | :--- |
| `H5000M-qmodem-next` | `mediatek-filogic-hiveton_h5000m-squashfs-sysupgrade-immortalwrt-master-wifi-yes-26.11.09-08.31.52.bin` |
| `H5000M-qmodem` | `mediatek-filogic-hiveton_h5000m-squashfs-sysupgrade-immortalwrt-master-wifi-yes-26.11.09-08.30.22.bin` |
| `H5000M-modem-pro` | `mediatek-filogic-hiveton_h5000m-squashfs-sysupgrade-VIKINGYFY-owrt-wifi-yes-26.11.09-08.30.06.bin` |

Release 标签虽已区分变体，但下载到本地后三个 `.bin` 无法分辨，只能靠时间戳猜，
存在刷错前端（Next / 传统 LuCI / Modem Pro）的风险。

### 改动

产物统一为 `<WRT_CONFIG>-<YYYYMMDD>[-<镜像类型>].<扩展名>`：`WRT_CONFIG` 本身即
`机型-模组插件`，日期取构建当天 8 位 `YYYYMMDD`（`Asia/Shanghai`）。

| 产物 | 新文件名 |
| :--- | :--- |
| MTK sysupgrade | `H5000M-qmodem-next-20261109-sysupgrade.bin` |
| MTK 传统版 | `H5000M-qmodem-20261109-sysupgrade.bin` |
| MTK Modem Pro | `H5000M-modem-pro-20261109-sysupgrade.bin` |
| 软件包清单 | `H5000M-qmodem-next-20261109.manifest` |
| 编译配置存档 | `H5000M-qmodem-next-20261109.config.txt` |
| X86 UEFI 镜像 | `X86-qmodem-next-20261109-combined-efi.img.gz` |
| X86 BIOS 镜像 | `X86-qmodem-next-20261109-combined.img.gz` |
| X86 虚拟磁盘 | `X86-qmodem-next-20261109-combined-efi.vmdk` |

- **镜像类型后缀必须保留**：X86 单次构建产出 12 个不同格式（EFI / BIOS、
  `img.gz` / `vmdk` / `iso`、`rootfs`、`kernel`），去掉后会互相覆盖；
- 源码 owner、分支、`wifi-yes` 与精确到秒的时间戳不再进文件名，仍完整保留在
  Release 标签与描述里；标签格式不变，`Auto-Clean.yml` 按标签分组不受影响；
- `index.html` 靠 `combined-efi` 及 `.bin` / `.vmdk` / `.iso` / `.txt` 关键字分类，
  新命名保留这些关键字，实时下载列表无需改动。

涉及文件：

| 文件 | 改动 |
| :--- | :--- |
| `.github/workflows/WRT-CORE.yml` | 新增 `WRT_DATE_SHORT`，与 `WRT_DATE` 由同一次 `date` 取出，避免跨零点导致标签与文件名日期不一致；`Package Firmware` 改用 `WRT_CONFIG` 前缀，按 sed 链从原始产物名剥离平台 / 设备 / `squashfs` 前缀得到镜像类型短标识 |
| `Scripts/OnlineUpgradePreset.sh` | `firmware_pattern` 改为锚定 `WRT_CONFIG` 与新日期（MTK `^<配置名>-[0-9]+-sysupgrade\.bin$`、X86 `^<配置名>-[0-9]+-combined-efi\.img\.gz$`），删除从 `.config` 的 `TARGET_DEVICE` 反推平台前缀的旧逻辑 |
| `README.md` | 新增「固件产物命名规则」章节，更新 OTA 预设对照表与 BIOS 镜像正则示例 |
| 现有 Release | 8 个 Release 共 42 个资产通过 GitHub API `PATCH /releases/assets/{id}` 直接改名，不重新上传文件 |

### 注意：旧固件 OTA 过渡

设备上的 `firmware_pattern` 在构建期固化进 `/etc/config/online-upgrade`，旧固件里仍是
平台前缀式正则（如 `^mediatek-filogic-hiveton_h5000m-squashfs-sysupgrade-.*\.bin$`），
**无法匹配新命名的资产**。已刷旧固件的设备需手动下载对应 `*-sysupgrade.bin` 刷一次
（X86 用 `*-combined-efi.img.gz`），或先在 LuCI 里把 `firmware_pattern` 改成新正则，
之后恢复一键 OTA；新固件出厂预设已是新正则，不受影响。

## [2026-11-08] 修复 X86 在线升级 Rust 产物自检误判 static-pie（编译成功却红掉）

### 背景

`OWRT-ALL` run [42428333664](https://github.com/LianXia233/H5000M-CI-Qmodem/actions/runs/42428333664)
的 `X86-qmodem-next` 与 `X86-qmodem` 双双停在
「Precompile online-upgrade Rust Backend (Official Rust SDK)」：

```
online-upgrade: ELF 64-bit LSB pie executable, x86-64, version 1 (SYSV), static-pie linked, stripped
##[error]…/root/usr/bin/online-upgrade 架构或链接方式不符（期望 x86_64 静态 musl ELF）
```

`cargo build` 本身是成功的（41.46s，产物 3814440 字节），红的只是产物自检 ——
断言把一份完全合格的静态二进制判成了不合格，后续 `Compile Firmware` / `Package
Firmware` / `Release Firmware` 全部被跳过，X86 当天出不了固件。

### 根因

上一笔引入的断言只认 `statically linked` 一种措辞：

```bash
file "$BIN_OUT" | grep -Eq "ELF 64-bit.*(ARM aarch64|x86-64).*statically linked"
```

而 Rust 的 musl target 在两种架构上默认链接形态并不相同（本地 rustc 1.98.0 实测）：

| target | `file` 措辞 | ELF 类型 |
| :--- | :--- | :--- |
| `x86_64-unknown-linux-musl` | `static-pie linked` | `ET_DYN`（pie executable） |
| `aarch64-unknown-linux-musl` | `statically linked` | `ET_EXEC`（executable） |

x86_64-musl 默认开启 static-PIE，`file` 因此打印 `static-pie linked`，正则失配。
MTK（aarch64）走的正是 classic static 分支，所以这条断言从引入起就只在 X86 上炸，
在 MTK 上永远不会暴露 —— 属架构相关的隐藏失配，不是网络或工具链抖动。

`readelf` 复核确认 static-pie 产物**确实是完全静态**：`PT_INTERP` 段 0 个、
`DT_NEEDED`/`RPATH`/`RUNPATH` 0 条。它虽有 DYNAMIC 段（static-PIE 靠其中的
RELA/RELACOUNT 在启动时自重定位，并带 `FLAGS_1: NOW PIE`），但没有任何共享库依赖，
设备上不需要加载器或共享 libc，可直接执行，
原断言的保护意图（拒绝动态链接、拒绝错架构）不应把它排除在外。

### 修复

`.github/workflows/WRT-CORE.yml` 的断言同时接受两种静态措辞，其余保持不变：

```bash
file "$BIN_OUT" | grep -Eq "ELF 64-bit.*(ARM aarch64|x86-64).*(statically linked|static-pie linked)"
```

不改编译参数：不去强行 `-no-pie` / `relocation-model=static` 把 x86_64 掰回
classic static。static-PIE 是 Rust musl target 的官方默认，与 `ring` 的汇编和
OpenWrt 交叉 gcc 的默认 specs 配合已验证可用，逆着默认改只会引入新的链接变数。

### 验证

从修改后的 YAML 中解析出该步骤真实的断言语句（非手抄正则）后实测：

- 正向：本地 `rustc --target x86_64-unknown-linux-musl` 与
  `--target aarch64-unknown-linux-musl` 产出的真二进制，两者均 PASS
  （x86_64 由修复前的 FAIL 转 PASS，aarch64 保持 PASS，MTK 无回归）；
- 负向：动态链接 musl（带 `ld-musl-x86_64.so.1` 解释器）、动态链接 aarch64
  （带 `ld-linux-aarch64.so.1`）、32 位 ARM 静态 ELF、Windows PE32+，四类全部仍被拒绝；
- `yaml.safe_load` 解析通过，`.yml` 行尾仍为 LF（`.gitattributes` 约定）。

### 文档

`README.md` 在「固件在线 OTA 升级」的 Rust 编译说明后补充两种架构的 `file`
措辞差异与 static-pie 的静态性依据，避免日后在设备上看到 `static-pie` 误判为装错产物。

### 已知非致命项（本次未改）

链接阶段有 `x86_64-openwrt-linux-musl-gcc: environment variable 'STAGING_DIR' not
defined` 警告，仅为 OpenWrt 交叉 gcc 的提示，不影响产物正确性，与本次失败无关。

## [2026-11-08] 全机型接入在线升级插件 v2，Rust 后端改用官方 SDK 编译

### 背景

仓库此前接入的是 `luci-app-online-upgrade` v1（`gooyjq/luci-app-online-upgrade`，
shell/lua 实现），机型适配靠 `Scripts/Handles.sh` 往固件里烙 `/etc/online-upgrade-device`
身份文件，再覆盖上游脚本与前端 JS。上游已升级为 v2（Rust 后端 + rpcd 接口，
`LianXia233/luci-app-online-upgrade`），设备身份文件、`online-upgrade.sh`、
`fix-frontend.py` 在新版本里都不再存在；同时 v2 的 `Build/Prepare`、`Build/Compile`
为空，若走 buildroot 交叉编译会装出没有二进制的空壳。

### 接入

- 新增 `Scripts/Packages-OnlineUpgrade.sh`：clone 上游到 `package/luci-app-online-upgrade`，
  清 `.git`/`.github`，文本文件转 LF 并按字节复核，断言 4 条结构前提
  （引用 `feeds/luci/luci.mk`、从 `./root/usr/bin/online-upgrade` 取二进制、
  `rust/Cargo.toml`、`root/etc/config/online-upgrade` 存在）；
- 守卫路径按内容判定、幂等处理：`90-online-upgrade-auto` 的存在性守卫若仍判 v1 的
  `/usr/bin/online-upgrade.sh`（v2 只装无后缀二进制），原样打包会让每次刷机首启
  误判"插件丢失"并从外部仓库拉 `.apk` 覆盖自编二进制。上游已在 `98a966a`
  （*fix: 修复 uci-defaults 存在性守卫对 v2 二进制路径判定错误并更新重装源仓库*）
  自行改为 `[ -x /usr/bin/online-upgrade ]`，因此脚本只在**检出 v1 路径时**才改写，
  上游已修复则跳过；随后双向断言（无 v1 残留、且存在针对真实二进制的 `-x`/`-f` 判定），
  并核对 Makefile 安装项 / 守卫判定 / 预编译落点三处同为 `/usr/bin/online-upgrade`；
- 包内唯一保留下来的 v1 引用是 `99-online-upgrade` 的 `rm -f /usr/bin/online-upgrade.sh`
  （清理 v1 遗留），属有意保留；脚本会列出全部 v1 引用，只允许 `rm -f` 清理语句存在，
  其余一律报错。注意不能对它做无差别改写 —— 那会变成删除 v2 的真实二进制；
  另：`upgrade.rs` 用 `include_str!` 把该守卫脚本编进二进制（升级时重写设备上的
  `/etc/uci-defaults/`），所以任何改写都必须在 `cargo build` 之前完成，WRT-CORE 中
  「Import」步骤排在「Precompile」之前，顺序不可调换；
- 新增 `Scripts/OnlineUpgradePreset.sh`，由 `Scripts/Settings.sh` 在 `make defconfig`
  之前调用，生成 `./files/etc/config/online-upgrade`（覆盖包自带 conffile）；
- `Scripts/Packages.sh` 移除 v1 的 `UPDATE_PACKAGE`，`Scripts/Handles.sh` 移除设备身份
  烙入与脚本覆盖，删除 `Scripts/online-upgrade/`（`99-online-upgrade`、
  `online-upgrade.sh`、`fix-frontend.py`）；
- `WRT-CORE.yml` 新增「Import luci-app-online-upgrade (All Models)」步骤，
  位于 `Update Feeds` 与 `Custom Packages` 之间，确保 defconfig 时包已就位。

### 各机型预设

配置键取自 Rust 源码（`uci.rs` 的 section `online-upgrade.settings`；
`github.rs` 的 `repo`/`tag`/`proxy`/`firmware_pattern`/`min_size_mb`；
`downloader.rs` 的 `dl_workers`/`dl_chunk_mb`/`dl_stall_sec`/`dl_retries`；
`upgrade.rs` 的 `expected_sha256`）。上游默认配置里的 `enabled`、`keep_config`、
`last_upgrade_version` 在 v2 代码中未被读取，预设不写入。

| 机型配置 | `tag` | `firmware_pattern` |
| :--- | :--- | :--- |
| H5000M-qmodem / -qmodem-next / -modem-pro | `latest@^H5000M-…-<owner>-` | `^mediatek-filogic-hiveton_h5000m-squashfs-sysupgrade-.*\.bin$` |
| AP3000M-qmodem / -qmodem-next / -modem-pro | `latest@^AP3000M-…-<owner>-` | `^mediatek-filogic-airpi_ap3000m-squashfs-sysupgrade-.*\.bin$` |
| X86-qmodem / -qmodem-next | `latest@^X86-…-<owner>-` | `^x86-64-generic-squashfs-combined-efi-.*\.img\.gz$` |

`tag` 必须带 `<owner>-`：`H5000M-qmodem` 是 `H5000M-qmodem-next` 的字符串前缀，
只写 `^H5000M-qmodem-` 会让前者命中后者的发布（已用真实 Release 标签验证）。

### Rust 编译方式

新增「Precompile online-upgrade Rust Backend (Official Rust SDK)」步骤（在
`Setup Host Rust Toolchain` 之前）：

- 用 rustup stable + `aarch64-unknown-linux-musl` / `x86_64-unknown-linux-musl`，
  不用 OpenWrt SDK 自带 rust（那条路要先构建 buildroot 的 rust/host，小时级）；
- 交叉 C 编译器取 OpenWrt 工具链（`<arch>-openwrt-linux-musl-gcc`），同时作为
  `cc` crate（ring 用）与 cargo linker；缺失时先 `make toolchain/install`；
- MTK 机型 `-C target-cpu=cortex-a53`（MT7981 为 A53），X86 不设 `target-cpu`；
- 不覆盖包内 profile（上游已固定 `opt-level=z`/`lto`/`codegen-units=1`/`panic=abort`/`strip`），
  strip 后再做一次幂等收尾并打印体积；
- 产物落到 `package/luci-app-online-upgrade/root/usr/bin/online-upgrade`，
  并用 `file` 断言为对应架构的静态 musl ELF，不符则构建失败（避免装出空壳/错架构）；
- 新增 `Swatinem/rust-cache@v2`，缓存 `~/.cargo` 与 `wrt/.rust-build/online-upgrade/target`，
  key 由 `Cargo.lock` 哈希决定，依赖未变时只做增量编译。

### 文档

`README.md` 重写「固件在线 OTA 升级」小节：各机型预设对照表、`tag` 前缀锚定的原因、
X86 BIOS/Legacy 的改法，以及官方 SDK 与 OpenWrt SDK 的差异（同为静态 musl、
panic=abort 一致，差异只在 rustc 版本与构建耗时）。

## [2026-11-06] 镜像按真实批量吞吐择优，初始化改为可续传重试

### 背景

上一笔 `fix(ci): 给初始化阶段的 apt 下载加超时与重试`（PR #26，`f19885b`）合入后，
当天 12:26 UTC 的 `OWRT-ALL`（run 127）仍然失败：`X86-qmodem-next` 停在
`Initialization Environment`，`Process completed with exit code 124` —— 传输超时与
重试都到位了，但下载本身根本不可能在预算内完成。

同一时段的兄弟仓库日志给出了原因：`azure.archive.ubuntu.com` 按 runner 随机命中吞吐
退化，实测约 50 kB/s（`texlive-binaries` 8.5 MB 走掉 3 分钟），而同一批 job 里
`deb.nodesource.com` 的 39.5 MB 一秒下完，另有若干 job 全程正常 —— 不是全网抖动，
加超时只会把「慢」变成「失败」，不会变快。

更要紧的是**测速方法本身是错的**。兄弟仓库 run 124 打印过同规格小文件（1.76 MB 的
`Packages.gz`）的探测结果：

```
apt 镜像实测吞吐（字节/秒）：azure=45627172 archive=1045578
```

小文件测的是连接建立，不是持续吞吐：探测把已经退化的 azure 判成快 44 倍，几分钟后
同一个镜像下 bulk `.deb` 只有 50 kB/s。用小文件判定不只是测不出退化，它会主动把
慢镜像选进来。本仓库此前没有任何镜像选择逻辑，故直接按修正后的方法新增。

### 变更

- **新增 `Select Apt Mirror` 步骤**：用 `Range` 取 `universe/.../Packages.xz`
  （15.0 MB，apt 自身要下载）的前 8 MB，在 azure 与 `archive.ubuntu.com` 之间实测
  择优。50 kB/s 时 8 MB 需 160 秒，必然顶到 `--max-time`；azure 正常时 8 MB 不到 1 秒，
  保持默认。代号取自 `/etc/os-release`，runner 换版后目标 404 会让两边都测到 0，
  判定退回「保持默认」，属安全降级而非误切换。
- **`99-ci-transfer-guard` 增加 `DPkg::Lock::Timeout "120"`**：锁竞争由 apt 自己等待，
  不再立刻 exit 100。
- **`init_build_environment.sh` 最多跑两次**：apt 已下载的 .deb 留在
  `/var/cache/apt/archives`，第二次只补缺的部分，等于断点续传；单次仍是 20 分钟上限。
  保持 `sudo` 在前、`timeout` 在后 —— 顺序写成 `timeout ... sudo apt` 时，超时只杀死
  `sudo`，其拉起的 `apt` 会成孤儿继续持有 `/var/lib/dpkg/lock-frontend`，之后每次 apt
  都卡在锁上（兄弟仓库当天就是这么空烧 30 分钟的）。失败时 `pgrep -a apt` 留下持锁者。

未删步骤、未放宽校验、未改编译参数与缓存键。

### 验证

- 工作流 YAML 通过解析，全部 `run:` 块通过 `bash -n`。
- 镜像判定逻辑用桩 `curl` 覆盖五个场景（azure 退化 / 两者都正常 / 两边都慢 /
  azure 更快 / 探测失败返回 0），切换与保持默认的结论均符合预期。
- 实际初始化耗时需在 fix 分支的 CI 上确认。

## [2026-11-06] 修复初始化阶段被 apt 下载卡死（runner 失联型失败）

### 背景

2026-11-06 的两次自动运行全部失败：`MTK-AUTO`（run `42142974224`，6 个 job）与
`OWRT-ALL`（run `42142974216`，2 个 job）。8 个 job 的失败注解都是同一句：

```
The hosted runner lost communication with the server. Anything in your workflow
that terminates the runner process, starves it for CPU/Memory, or blocks its
network access can cause this error.
```

且全部停在 `Initialization Environment`（第 3 个步骤），后续步骤仍是 `pending`；
job 从 01:18 UTC 起跑了 1 小时 14 分到 3 小时 30 分不等才被判失败。这些 job 的日志
端点返回 `BlobNotFound`——runner 失联时日志没能上传，所以"失联"本身不是脚本报错。

复现与定位：11:17 UTC 重跑 `H5000M-qmodem-next` 一个 job，同样卡在初始化
（正常只需 4~5 分钟，卡了 20 分钟以上）。取消该 job 后日志可以取到，停在 apt 下载：

```
2026-11-06T11:29:34Z 0 upgraded, 303 newly installed, 0 to remove and 0 not upgraded.
2026-11-06T11:29:34Z Need to get 661 MB of archives.
2026-11-06T11:29:37Z Get:2 ... fonts-droid-fallback all 1:6.0.1r16-1.1build1 [1805 kB]
2026-11-06T11:30:23Z Get:3 ... irqbalance amd64 1.9.3-2ubuntu5 [47.5 kB]
2026-11-06T11:31:15Z Get:5 ... libfile-next-perl all 1.18-1 [17.2 kB]
2026-11-06T11:31:21Z Get:9 ... openjdk-21-jre-headless amd64 [46.5 MB]
（11:31:21 之后到 11:38:30 取消，7 分钟无任何进展）
```

47.5 kB 的单包用了 46 秒、17.2 kB 用了 51 秒，是 runner 出口网络严重降速的典型表现。
同一时刻在 `northcentralus` 地域跑一条只做初始化、带超时的诊断任务，同样的
661 MB 依赖在约 2 分钟内下完、整条初始化 5 分钟结束——说明仓库脚本与上游 feed 都正常，
问题在个别 runner（本次卡死那台在 `westus2`）的网络链路上。同一夜 `OpenWRT-CI`、
`OpenWRT-CI-H5000M` 两个仓库也是同样症状，三者共用同一个上游初始化脚本。

### 变更

`.github/workflows/WRT-CORE.yml` 的 `Initialization Environment`：

- 新增 `/etc/apt/apt.conf.d/99-ci-transfer-guard`：`Acquire::http::Timeout` /
  `Acquire::https::Timeout` 20 秒、`Acquire::Retries` 3 次、关闭 HTTP 流水线；
  下载卡住时约一分钟内即非零退出，失败点留在日志里，而不是把 job 拖到平台判失联；
- 仓库自身的 `apt purge / update / install` 全部加 `timeout`（300/300/420 秒）；
- 上游 `init_build_environment.sh` 改为先 `curl --max-time 60 --retry 3` 落盘、
  `wc -c` 校验，再以 `timeout -k 30 1200` 限时执行（原写法 `bash <(curl ...)`
  在网络卡住时会给 bash 喂空脚本，步骤反而"成功"，问题推迟到后面才炸）。

只加超时与重试，未删除任何步骤、未放宽任何校验、未改编译参数与缓存键。

### 验证

- 诊断任务（`diag/init-hang` 分支）在同一套命令下 5 分钟内跑完，退出码全为 0；
- PR 分支上用 `WRT-BUILD` 手动触发一次完整构建（见 PR 描述）。

## [2026-11-04] 修复 runner 根分区耗尽（X86-qmodem-next 构建中段失败）

### 背景

2026-11-04 的 `OWRT-ALL` 运行里 `X86-qmodem-next` 失败，注解是：

```
System.IO.IOException: No space left on device :
'/home/runner/actions-runner/cached/2.338.2/_diag/Worker_20261104-005940-utc.log'
```

这不是编译错误，而是构建进行到 49 分钟时把**根分区**写满了——连 runner 自己的
诊断日志都落不了盘，job 直接被判失败。`/mnt/build_wrt` 只解决了「构建目录放哪」，
并没有解决「根分区还剩多少」：托管 runner 预装的 .NET、Android SDK、GH CLI 缓存、
CodeQL、Boost、Swift、Az、HostedToolCache 等合计占十几 GB，X86 全量编译（工具链 +
内核 + Rust 插件 + qmodem 依赖）再叠上缓存回填，很容易顶到上限。

### 变更

- `.github/workflows/WRT-CORE.yml`（所有机型共用的编译核心，`WRT-BUILD` /
  `OWRT-ALL` / `MTK-AUTO` 都经它执行）：
  - `Initialization Environment` 开头新增磁盘释放：删除 `dotnet`、`android`、
    `ghc`、`CodeQL`、`hostedtoolcache`（node/go）、`boost`、`ghcup`、`az`、
    `microsoft`、`swift`，并 `docker image prune --all --force`，约腾出 25GB；
  - 步骤末尾打印 `df -h / /mnt`，把可用空间写进日志，后续若再爆盘可直接对照；
  - 保留 swap：X86 链接阶段吃内存，关 swap 反而更容易 OOM。

未改编译参数、未动缓存键，构建产物与之前一致。

## [2026-10-31] 默认主题切换为 luci-theme-vantage（Aurora 保留为可选）

### 背景

上游 VIKINGYFY/OpenWRT-CI 已把默认主题从 aurora 改为 `anothaDev/luci-theme-vantage`
（`WRT_THEME: vantage`）。本仓库同步该做法：默认主题改为 vantage，同时**不删除**
Aurora——`luci-theme-aurora` 与 `luci-app-aurora-config` 继续编入固件，只是不再占用
默认样式，用户可在「系统 → 语言和界面」随时切回。

这里有一个与"直接改一行 WRT_THEME"不同的地方：上游切主题时并没有保留旧主题，
本仓库要保留 Aurora，于是多出两个必须显式处理的问题。

1. **配套包名不统一**。原脚本固定拼 `CONFIG_PACKAGE_luci-app-$WRT_THEME-config`，
   对 aurora 成立（`luci-app-aurora-config`），对 vantage 是
   `luci-app-vantage-config`——该包不存在。`.config` 中不存在的符号会被 defconfig
   静默丢弃，随即触发 `Scripts/check_defconfig.py` 的「请求 y 却未生效」硬断言，
   构建在 Verify Config 步骤直接失败。
2. **默认样式并非由集合依赖唯一决定**。脚本开头把
   `feeds/luci/collections/*/Makefile` 里的 `luci-theme-bootstrap` 换成
   `luci-theme-$WRT_THEME`，只能保证「该主题被安装」。真正决定默认样式的是
   `/etc/config/luci` 的 `luci.main.mediaurlbase`，而它是 conffile：sysupgrade 保留
   旧配置时该值仍是 `/luci-static/aurora`。主题包自带的
   `30_luci-theme-*` 脚本只在 `luci.themes.<Name>` 首次注册时才写 mediaurlbase，
   对"升级上来的设备"完全不生效。

### 变更

- `Scripts/Packages.sh`：新增 `UPDATE_PACKAGE "vantage" "anothaDev/luci-theme-vantage"
  "main"`。该仓库根目录不是包，内含 `luci-theme-vantage/`（主题）与
  `luci-app-vantage/`（仪表盘）两个子目录，克隆到 `package/luci-theme-vantage` 后
  由 buildroot 递归扫描注册，与 argon 的多包仓库同一形态。aurora / aurora-config
  两行保持不变。
- `Scripts/Settings.sh`：
  - 主题配套包改为白名单映射（aurora → `luci-app-aurora-config`、
    vantage → `luci-app-vantage`、argon → `luci-app-argon-config`），不再盲拼
    `-config` 后缀，杜绝写出不存在的符号。
  - `WRT_THEME != aurora` 时追加 `luci-theme-aurora` + `luci-app-aurora-config`，
    把 Aurora 作为可选主题保留在固件里。
  - 新增「默认主题种子」段：构建期生成
    `files/etc/uci-defaults/40-luci-default-theme`，其文件名字典序排在
    `30_luci-theme-*` 之后，首启动时把 `luci.main.mediaurlbase` 指向
    `/luci-static/$WRT_THEME`，并以 `luci.main.theme_seeded` 记录已种子的默认主题
    ——同一代主题只种一次，用户此后自选的主题不会被每次升级重置；日后再次更换
    默认主题时该值不等，种子会重新生效。主题目录不存在（未编入）时脚本直接退出，
    不会在配置里留下坏路径。
- `Scripts/Handles.sh`：新增 vantage 进度条标签字体修复
  （`anothaDev/luci-theme-vantage#52`，与上游 CI 同一 sed 表达式）：把
  `.cbi-progressbar::before` 的
  `font: 500 var(--fs-micro)/1.2 var(--mono)` 改为 `font: inherit; line-height: normal`，
  避免取值标签用等宽字体在窄屏/中文下被截断。补丁前先统计目标串出现次数，命中与否
  都写入日志，上游若已自行修正则自动跳过而不是静默"假修复"。
- `Config/OWRT-DEFAULT.txt`：`WRT_THEME=aurora` → `vantage`，并注明 Aurora 仍编入
  固件、仅不再默认。

### 验证

- Settings.sh 主题段在三组 `WRT_THEME` 下实跑（隔离目录，仅取该段代码）：
  `vantage` → `luci-theme-vantage` + `luci-app-vantage` + `luci-theme-aurora` +
  `luci-app-aurora-config`；`aurora` → 与改动前完全一致（两项，无重复）；
  `argon` → `luci-theme-argon` + `luci-theme-aurora` + `luci-app-aurora-config`。
- 种子脚本用桩 `uci` + 临时 `www/luci-static` 复现三种情形：未种子 → 依次
  `set luci.themes.Vantage` / `mediaurlbase` / `theme_seeded` 并 commit；
  已种子 vantage → 无任何写操作；主题未编入 → 无任何写操作。
- vantage CSS 补丁对本仓库当前上游（v1.0.11）`vantage.css` 做 dry-run：
  仅第 2673 行 `font:` 一行被替换，其余零改动。
- `luci-app-vantage` 依赖 `luci-base`、`rpcd`、`rpcd-mod-iwinfo`、`rpcd-mod-ucode`、
  `ucode-mod-{uci,ubus,fs}`，均为 immortalwrt 现成包，不引入新的构建期编译。

## [2026-10-31] 移除 firewall4 fullcone 补丁替换 workaround（上游已同步刷新）

### 背景

run #137（2026-10-27）时 immortalwrt 上游把 firewall4 升级到
2026.10.26~bac1d656，feed 内的 001-firewall4-add-support-for-fullcone-nat.patch
短暂失配，于是 6292c2d2 引入了"用仓库内已知良好刷新版原地替换"的 workaround
（`.github/workflows/WRT-CORE.yml` Update Feeds 步骤）。

2026-10-31 上游（Merge Official Source）把 firewall4 再次升级到
2026.10.29~e6f600c4，并已随版本同步刷新了该补丁：`parse_policy` 枚举在
`"masquerade"` 后新增 `"npt"`，行号整体后移。而仓库内固定基于 bac1d656 的
旧快照未随之更新，hunk #5（插入 `"fullcone"` 策略处）的上下文失配，
`patch` 报 `Hunk #5 FAILED at 1543`，整个 prepare 阶段中断——
run 41149352961 的 X86-qmodem / X86-qmodem-next 两个 job 全部
在 Compile Firmware 步骤失败。workaround 从保护项变成了破坏源。

### 变更

- `.github/workflows/WRT-CORE.yml`：删除 firewall4 补丁替换 workaround，
  恢复直接使用 feed 内随版本同步维护的补丁；原位留有说明注释与
  竞态复现时的处置参照。
- `Scripts/patches/firewall4-001-fullcone-nat-refresh.patch`：删除。
  已无引用，且固定版本快照必然随上游演进失效，保留只会误导。

### 验证

- `git.openwrt.org/project/firewall4.git` 于
  e6f600c458bda7bc2d87b07e78fd06b50c9d7131 检出后 `patch -p1 --dry-run`
  应用 immortalwrt master 当前补丁：4 个文件全部通过（exit 0）；
  应用仓库内旧快照则复现 CI 同款 `Hunk #5 FAILED at 1543`（exit 1），
  证实移除方向正确。
- 推送后触发 OWRT-ALL（workflow_dispatch）验证编译恢复。

## [2026-10-30] 修复 homeproxy ucode 模块导出缺失（hasForceProxyRules）

### 背景

`Scripts/homeproxy/generate_client.uc` 覆盖上游 `luci-app-homeproxy` 的同名
脚本，该版本在 `import { ... } from 'homeproxy'` 中引入了
`hasForceProxyRules`，并用它决定 `bypass_mainland_china` 模式是否启用
geoip-cn 快速旁路。但覆盖只替换了 `generate_client.uc` 与
`update_subscriptions.uc`，`homeproxy.uc` 仍来自 `VIKINGYFY/packages`，
其中并未导出该符号，构建出的固件在服务启动与订阅更新阶段直接抛：

    Syntax error: Module /etc/homeproxy/scripts/homeproxy.uc does not export 'hasForceProxyRules'

客户端配置因此无法生成，`/var/run/homeproxy/sing-box-c.json` 缺失，
代理全面失效，订阅更新以 exit code 2 退出。

### 变更

- `Scripts/Handles.sh`：在 homeproxy ucode 修复段之后新增幂等补丁逻辑，
  仅当 `generate_client.uc` 引用该符号且 `homeproxy.uc` 未导出时才追加
  实现；上游补齐后该段自动跳过，不会与上游更新冲突。
- `Scripts/homeproxy/generate_client.uc`：不做改动，保持现有覆盖版本。

### 验证

修复后 `ucode -L /etc/homeproxy/scripts -e 'import { hasForceProxyRules } from "homeproxy"'`
导入通过；`sing-box check` 无 error；无 Proxy List 时
`route_exclude_address_set` 正确输出 `["geoip-cn"]`（快速旁路生效）；
代理与直连均正常。

## [2026-10-28] UPnP 插件改用 VIKINGYFY/packages 源（miniupnpd + luci-app-upnp）

### 背景

上游 VIKINGYFY/OpenWRT-CI 于 2026-10-27 把 `miniupnpd` 与 `luci-app-upnp`
纳入其 `VIKINGYFY/packages` 仓库，并在 viking 包组中启用。本仓库同步该
做法，UPnP（IGD / PCP / NAT-PMP 端口自动映射）改用同一维护源，与上游
保持一致的版本节奏与补丁基线。

**未涉及主题**：本仓库默认主题仍为 aurora（`Config/OWRT-DEFAULT.txt` 的
`WRT_THEME=aurora`、`Packages.sh` 的 aurora / aurora-config 源、
`Handles.sh` 的 aurora 菜单样式修复均原样保留），本次不做主题相关改动。

### 改动

- `Scripts/Packages.sh`：viking 包组清理名单追加 `miniupnpd`、
  `luci-app-upnp`：

  ```diff
  -UPDATE_PACKAGE "viking" "VIKINGYFY/packages" "main" "" "axonhub gecoosac sing-box luci-app-homeproxy luci-app-timewol luci-app-wolplus luci-app-wolultra"
  +UPDATE_PACKAGE "viking" "VIKINGYFY/packages" "main" "" "axonhub gecoosac miniupnpd sing-box luci-app-homeproxy luci-app-timewol luci-app-upnp luci-app-wolplus luci-app-wolultra"
  ```

  该名单在克隆前会 `rm -rf` 掉 `../feeds/luci/`、`../feeds/packages/` 下所有
  名字匹配的目录，因此 immortalwrt feeds 自带的 `miniupnpd` /
  `luci-app-upnp` 会被清除，改用 viking 源。

### 说明

- 编译配置无需改动：`Config/GENERAL.txt` 已有
  `CONFIG_PACKAGE_luci-app-upnp=y`（在「新增实用插件」区块内），且各机型
  均会叠加 GENERAL.txt；
- `miniupnpd` 不需要单独选中：`luci-app-upnp` 的
  `LUCI_DEPENDS:=+luci-base +miniupnpd +rpcd-mod-ucode` 会自动带出；
  viking 源的 `miniupnpd` 用 `PROVIDES:=miniupnpd` + `DEFAULT_VARIANT:=1`
  定义两个变体（`miniupnpd-iptables` / `miniupnpd-nftables`），依赖
  `+miniupnpd` 会解析到默认的 **nftables 变体**，与本仓库使用
  `CONFIG_PACKAGE_kmod-nft-*`（firewall4）的栈一致；
- 版本约束自洽：`luci-app-upnp` 的
  `LUCI_EXTRA_DEPENDS:=miniupnpd (>=20261027-r7)` 与同源 `miniupnpd` 的
  `PKG_VERSION:=20261027` / `PKG_RELEASE:=7` 完全吻合，不会在 world 安装
  阶段因约束不满足而失败（与 homeproxy 的 sing-box ≥1.15.0 那类问题同构，
  此处不存在）；
- 与现有 feed 补丁修复的兼容：`WRT-CORE.yml` 的「Update Feeds」步骤中有三处
  针对 immortalwrt feeds 的 `feeds/packages/net/miniupnpd/patches/` 修复
  （移除 020 / 030、用 `Scripts/patches/miniupnpd-040-improve-logging-2.3.11.patch`
  替换 040）。这些步骤均带 `-f` 守卫，而本改动会在后续「Custom Packages」
  阶段删除整个 feeds miniupnpd 目录，故它们自动退化为 no-op，**不会报错、
  无需删除**，作为以后切回 feeds 源时的保险保留；
- viking 源的 `miniupnpd/patches/` 仅含 `010-upnp-igdv2-compat.patch` 与
  `900-miniupnpd-format-xml-to-make-some-app-happy.patch`，正是 CHANGELOG
  [2026-10-18] 条目中已独立复验「补丁链整链通过」的两个，不会复现 2.3.11
  那次的补丁失配中断；
- 配置硬断言（`Scripts/check_defconfig.py` 的 `check_requested`）会校验
  `.config.requested` 中每个 `=y` 符号在 defconfig 后仍为 y；本改动下
  `CONFIG_PACKAGE_luci-app-upnp=y` 仍可满足（包已就位、版本约束吻合），
  不会触发「配置被 defconfig 静默丢弃」报错。

## [2026-10-24] 修复 MTK-AUTO #133：find -exec 语法错误、kmod-nft-fullcone 断言误报与时区 sed 分隔符

### 背景

MTK-AUTO #133（`40045570266`）六个 job 的失败情况：

| Job | 步骤 | 现象 |
|---|---|---|
| AP3000M-qmodem / -next / -modem-pro | Custom Packages | `find: missing argument to '-exec'`，退出码 1 |
| H5000M-modem-pro | Verify Config | `CONFIG_PACKAGE_kmod-nft-fullcone: 请求 y -> 实际 <缺失>` |
| H5000M-qmodem / -next | Compile Firmware | 编译中被取消（非代码问题） |

三个 AP3000M job 的根因是 PR #24 为修 shellcheck SC2067 把
`-exec cp -rf {} ./ \;` 改成了 `-exec cp -rf {} ./ +`。GNU find 只有在 `+`
**紧跟** `{}` 时才把它当作 `-exec` 的结束符；中间插入 `./` 后 `+` 只是 `cp`
的普通参数，find 遍历完所有参数仍找不到结束符，直接报错并以非零退出。
此前没有 `set -e` 时该错误被忽略（目录实际未拷贝），加上 `set -e` 后直接中断
Custom Packages，`luci-app-airpi-fancontrol` / `airpi-gpio-fan` 未进入
`package/`，后续断言也无从执行。

H5000M-modem-pro 的根因是符号本身在 VIKINGYFY/immortalwrt 中不存在：
该分支用 fullconenat-sonic（内核 + firewall4 补丁，默认 `option fullcone 1`）
实现 fullcone，树里没有 `kmod-nft-fullcone`；而 immortalwrt 主线与
chasey-dev 分支由 `package/network/utils/fullconenat-nft` 提供该模块，且
firewall4 自身 `DEPENDS:=+kmod-nft-fullcone`，无需显式请求。PR #24 新增的
逐符号断言因此把它判为「静默丢弃」。

### 改动

- `Scripts/Packages.sh`：`UPDATE_PACKAGE` 的 `all` 分支恢复 `\;` 结束
  `-exec`，并加注释说明 `+` 只能在紧跟 `{}` 时使用，避免再次被误"修复"。
- `Scripts/Settings.sh`：
  - 拼接配置后按源码树实际能力裁剪 `CONFIG_PACKAGE_kmod-nft-fullcone`：
    在 `package/` 中找不到 `KernelPackage/nft-fullcone` 定义时从 `.config`
    删除该请求（fullcone 由源码内置方案实现），否则保留；
  - `zonename` 的 sed 改用 `|` 作分隔符。`WRT_ZONENAME=Asia/Shanghai` 含 `/`，
    原先替换串未转义，sed 报 `unknown option to 's'`，时区名静默停留在 UTC。

### 验证

- 本地复现：`find ./repo/ -mindepth 1 -maxdepth 1 -type d -exec cp -rf {} ./ +`
  输出 `missing argument to '-exec'`、退出码 1；改回 `\;` 后正常拷贝目录。
- 用伪造的 immortalwrt / VIKINGYFY 两种 `package/` 结构验证裁剪逻辑：
  前者保留符号，后者删除符号且 `.config` 其余内容不变。
- 用含 `zonename='UTC'` 的样例验证新版 sed 正确写入 `Asia/Shanghai`。
- `bash -n Scripts/Packages.sh`、`bash -n Scripts/Settings.sh` 通过。
- 未执行完整编译：需要在下次 MTK-AUTO / WRT-BUILD 运行中确认。

## [2026-10-23] QModem 六配置全链路加固：defconfig 硬断言、feed 失败即中止、Modem Pro 源头隔离

### 背景

对 H5000M-qmodem / H5000M-qmodem-next / AP3000M-qmodem / AP3000M-qmodem-next /
X86-qmodem / X86-qmodem-next 六套配置做逐符号核对，并用本地 ImmortalWrt master
（`e695009`）按 CI 同构流程（feeds install → Packages.sh QModem 段 → 配置拼接 →
Settings.sh → defconfig）复现。确认 QModem 核心/前端/短信栈在主线上均已进固件，
但仍存在若干「配置写了、defconfig 静默丢弃」的符号，以及 QModem feed 注册失败后
CI 仍可能继续执行、Modem Pro 仍会克隆 QModem 仓库等问题。

### 改动

- `Scripts/Packages.sh`：
  - 顶部加入 `set -e -o pipefail`。此前克隆/解包/feed 注册失败只会 `return 1`，
    调用处继续执行，最终退出码取自末尾 `PRIVATE.sh` 判断，构建可能带缺包"成功"；
  - `UPDATE_PACKAGE` 克隆失败、`pkg` 模式解压找不到包时输出 `::error::` 并中止；
  - `REGISTER_QMODEM_FEED` 校验 `package/QModem` 与 `../QModem` 冲突、克隆目录、
    feeds 配置与 `feeds update/install` 返回值，任一失败输出 `::error::` 并中止；
  - `FIX_QMODEM_VERSION` 正则同时覆盖 `-rc.N` 与 `-rcN`；
  - `*-modem-pro` 配置在源头跳过 QModem 克隆、feed 注册与
    `luci-app-qmodem-generic`，避免 QModem 包元数据污染 Modem Pro 的包索引。
- `Scripts/check_defconfig.py`（新增）：
  - 逐符号断言：合并后请求的每个 `CONFIG_*=y` 必须在 defconfig 后仍为 `y`
    （专门捕获 Kconfig 静默丢弃）；
  - 变体断言：QModem 核心/通用 QMI/SEAL/Tom CM/短信栈/前端互斥/中文翻译；
    Modem Pro 必须与 qmodem 全生态隔离且启用 `kmod-usb-net-qmi-wwan`；
  - 机型断言：H5000M / AP3000M 设备 profile 与专有插件、X86 的 GRUB/ISO、
    `kmod-mt76x2`、RTL8821CE/8822CE、`kmod-usb-xhci-hcd`。
- `.github/workflows/WRT-CORE.yml`：
  - Custom Settings 在任何模式下都加载 `GENERAL.txt`（此前 TEST 模式跳过，
    生成的 `.config` 与实际固件相差数百符号）；
  - defconfig 前保存 `.config.requested`，新增「Verify Config (Defconfig
    Assertions)」步骤，失败以 `::error::` 阻断构建。
- `Config/GENERAL.txt`：
  - 新增 `CONFIG_PACKAGE_audio-support=y`（`kmod-sound-core` / `kmod-usb-audio`
    的 Kconfig 门控，缺它会被静默丢弃）；
  - 移除 `kmod-usb-xhci`（旧符号，当前只有隐藏的 `kmod-usb-xhci-hcd`，由平台
    xHCI 驱动自动选中）；
  - `kmod-mtd-rw` / `nand-utils` / `cpufreq` 移到 MTK 机型配置（x86 无
    NAND/ARM 依赖，留在 GENERAL 会被丢弃）。
- 六套 MTK 配置（H5000M/AP3000M × qmodem/qmodem-next/modem-pro）：承接上述三个
  平台专属工具；移除错误的 `CONFIG_TARGET_MULTI_PROFILE=n`（GENERAL 后加载会
  覆盖它，且会使 `TARGET_DEVICE_*` 不可见）。
- `Config/X86-qmodem*.txt`：移除不存在的 `CONFIG_EFI_IMAGES`；`kmod-mt76x2e`
  更正为实际包名 `kmod-mt76x2`；hidden 的 `kmod-rtw88/-pci/-usb` 与
  `8821c/8822b/8822c` 改为可见设备包（8821ce/8821cu/8822be/8822bu/8822ce/
  8822cu/8723de/8723du/8812au/8821au/8814ae/8814au），rtw89 保留可见的
  8852ae/be/ce。
- `Config/QMODEM*.txt` / `Config/MODEM-PRO.txt` / MTK 配置注释：按当前
  hardware-support 实际门控范围与 Modem Pro 隔离行为改写，避免误导后续维护。
- `.github/workflows/Auto-Clean.yml`：keep-latest 改为按 `Config/*.txt` 配置名
  最长前缀分组（含 X86），修复 `-VIKINGYFY-owrt-` / `-chasey-dev-` 标签无法按
  机型归组的问题；找不到配置时 `::error::` 退出。
- `README.md` / `index.html` / `Config/OWRT-DEFAULT.txt`：H5000M 硬件更正为
  MT7987A + MT7996E（原误写 MT7986）。

### 验证

本地 ImmortalWrt master `e695009`，feeds install 后执行 QModem feed 注册与
Packages.sh，再按 CI 顺序拼接配置并 `make defconfig`，结果：

| 配置 | 请求 y | defconfig 后 y | 结果 |
|---|---:|---:|---|
| H5000M-qmodem-next | 141 | 1125 | 通过 |
| H5000M-qmodem | 142 | 1116 | 通过 |
| AP3000M-qmodem-next | 150 | 1165 | 通过 |
| AP3000M-qmodem | 151 | 1156 | 通过 |
| X86-qmodem-next | 205 | 1321 | 通过 |
| X86-qmodem | 206 | 1312 | 通过 |

- Modem Pro 隔离回归：清空 QModem 克隆/feed 后以 `H5000M-modem-pro` 运行
  Packages.sh，确认未重新克隆 QModem、未注册 `src-link qmodem`、
  `package/feeds/qmodem` 不存在；随后 H5000M-modem-pro（133→1091）与
  AP3000M-modem-pro（142→1131）defconfig 断言全部通过。
- 负向对照：旧 H5000M 配置被检出 3 个丢弃符号 + 缺 audio-support；旧 X86
  配置被检出 14 个丢弃符号 + 3 个驱动断言失败，证明断言能真实拦截。
- `bash -n Scripts/Packages.sh`、`python3 -m py_compile`、两个 workflow 的
  `yaml.safe_load` 均通过；Auto-Clean 分组用构造标签验证
  （H5000M-qmodem-next / H5000M-qmodem / X86-qmodem 等均正确归组）。

### 未执行

- 未执行完整固件编译：沙箱到 GitHub 的网络不稳定，`feeds update -a` 的
  routing/telephony/video 与部分浅克隆（openwrt-passwall 等）出现 TLS
  超时/中断，无法完成全量 feed 与 toolchain 下载。本次结论来自真实
  `make defconfig` 与 feed 注册实测，不等同于完整编译验证；端到端编译仍需
  下一次 CI 运行确认。
- CI 需要 `set -e` 后所有 Packages.sh 克隆均成功；若 GitHub 网络抖动导致
  任一非 QModem 仓库克隆失败，现在会按设计中止并给出 `::error::`，不再
  静默产出缺包固件。

## [2026-10-23] X86 源码固定 immortalwrt master；补充 AP3000M 双源码网口差异提醒

### 背景

- X86 平台（`X86-qmodem-next` / `X86-qmodem`）统一固定使用
  `immortalwrt/immortalwrt` 的 `master` 分支；即使 `WRT-BUILD` 中选择了其他
  `SOURCE`，也会覆盖为 immortalwrt 并给出警告，避免 X86 误用第三方分支。
- AP3000M 两套源码的 LAN / WAN 网口映射相反，用户在 QModem 与 Modem Pro
  固件之间切换刷机后需要自行调换网线，文档需显著提醒。

### 改动

- `.github/workflows/WRT-BUILD.yml`：
  - `resolve` 任务新增 `source` 输出；`CONFIG=X86-*` 时固定解析为
    `immortalwrt/immortalwrt` + `master`，所选 `SOURCE` 不同则输出 warning。
  - `WRT_REPO` / `WRT_SOURCE` 改用解析后的源码，确保实际构建与运行摘要一致。
- `README.md`：`WRT-BUILD` 说明与手动构建步骤更新 X86 固定规则；Modem Pro
  对比表新增 AP3000M 网口映射行；AP3000M 章节新增网口顺序警告。
- `Config/AP3000M-modem-pro.txt`：新增网口映射提醒注释。
- `index.html`：AP3000M 硬件卡新增网口顺序条目，初次接入指引新增互刷后调换
  网线提醒，流水线职责表同步 X86 固定规则。
- `CHANGELOG.md`：本条目。

### 说明

- 源码策略：X86 仅 `immortalwrt/master`；H5000M / AP3000M 默认
  `immortalwrt/master`，选择 `VIKINGYFY` 时用 `owrt`，`chasey-dev` 用 `25.12`。
- AP3000M 网口相反仅涉及物理网线接法，与 IP、防火墙等配置无关，
  调换网线即可恢复上网。

### 验证

- `WRT-BUILD` 通过 YAML 解析校验；`resolve` 逻辑覆盖 X86 固定与 MTK
  三种源码仓库组合。

## [2026-10-23] Modem Pro 源码切换至 VIKINGYFY owrt，WRT-BUILD 分支自动匹配

### 背景

按方案区分源码基线：两套 Modem Pro 配置改用 `VIKINGYFY/immortalwrt` 的 `owrt`
分支构建，QModem 配置继续使用 `immortalwrt/immortalwrt` 的 `master`。
同时 `WRT-BUILD` 原先需手动填写 `BRANCH`，容易选错（如 `immortalwrt` + `owrt`），
改为选定源码仓库后由流水线自动匹配分支。

### 改动

- `.github/workflows/MTK-AUTO.yml`：`H5000M-modem-pro` / `AP3000M-modem-pro` 的
  `SOURCE` / `BRANCH` 改为 `VIKINGYFY/immortalwrt` + `owrt`；QModem 四个 job 不变。
- `.github/workflows/WRT-BUILD.yml`：移除手动 `BRANCH` 输入，新增 `resolve` 任务，
  按 `SOURCE`（并结合 `CONFIG`）推导分支：
  - `immortalwrt/immortalwrt` → `master`
  - `chasey-dev/immortalwrt-mt798x-rebase` → `25.12`
  - `VIKINGYFY/immortalwrt` → H5000M / AP3000M 用 `owrt`，其余平台用 `main`

  解析结果经 `needs.resolve.outputs.branch` 传给 `WRT-CORE`，并写入运行摘要。
- `README.md`：源码矩阵、Modem Pro 对比表、工作流一览与手动构建步骤同步。
- `index.html`：硬件矩阵、方案说明与流水线职责表同步。
- `CHANGELOG.md`：本条目。

### 说明

- GitHub Actions 的 `workflow_dispatch` 不支持「仓库 → 分支」联动下拉，故由 `resolve`
  任务在运行开始时自动推导；UI 上已移除分支字段，避免手动误选。
- Release / tag 的源码标识随之变为 `VIKINGYFY-owrt`（如
  `H5000M-modem-pro-VIKINGYFY-owrt-<日期>`）；落地页按 tag 前缀与子串解析，无需适配。
- 工具链缓存键包含源码名与分支，Modem Pro 将使用
  `wrt-tc-...-VIKINGYFY-owrt-...` 命名空间，首次定时构建为冷编译。

### 验证

- `MTK-AUTO` / `WRT-BUILD` / `WRT-CORE` 均通过 YAML 解析校验。
- 端到端确认待下一次定时构建或 `WRT-BUILD` 手动触发。

## [2026-10-23] Modem Pro 纳入 MTK-AUTO 每日自动编译

### 背景

`H5000M-modem-pro` / `AP3000M-modem-pro` 此前仅能通过 `WRT-BUILD` 手动触发。
现将其加入 `MTK-AUTO` 定时矩阵，与两套 QModem 配置一样在每日 Auto-Clean 之后
自动构建并发版，用户无需再手动发起。

### 改动

- `.github/workflows/MTK-AUTO.yml`：矩阵新增 `H5000M-modem-pro`、
  `AP3000M-modem-pro`，MTK 每款机型由双版本扩展为三版本
  （`-qmodem-next` / `-qmodem` / `-modem-pro`）；定时任务由 4 个 job 增至 6 个。
- `README.md`：工作流一览更新 `MTK-AUTO` 职责为三版本固件；方案对比与目录说明
  同步 Modem Pro 覆盖 H5000M / AP3000M。
- `index.html`：流水线职责表与蜂窝方案说明同步三版本描述。
- `Config/MODEM-PRO.txt`、`Scripts/Packages.sh`：注释由「AP3000M 专属」更正为
  「H5000M / AP3000M 共用」。
- `CHANGELOG.md`：本条目。

### 无需改动的部分

- `.github/workflows/WRT-CORE.yml`：`*-modem-pro` 变体识别、`MODEM_PRO_HOST_RUST=1`
  注入、「Seed Modem-Pro Config」与「Setup Host Rust Toolchain」均按配置名后缀匹配，
  定时触发与手动触发走同一条通路。
- `Scripts/Packages.sh`：`*-modem-pro` 门控拉取并注册 `modem_pro` 本地 feed 的逻辑不变。
- `Auto-Clean.yml`：keep-latest 按 `-immortalwrt-` 前的机型名分组，新变体
  （如 `H5000M-modem-pro`）即为独立分组，清理行为符合预期。

### 验证

- `.github/workflows/MTK-AUTO.yml` 通过 YAML 语法校验。
- 端到端确认待下一次定时构建（Auto-Clean 完成后）或手动 `workflow_dispatch`。

## [2026-10-20] H5000M 新增 Modem Pro 统一模组方案配置（独立编译目标）

### 背景

为 Hiveton H5000M 增加一套与现有 QModem 配置并列、完全独立的编译目标，
引入第三方模组管理栈 [LianXia233/modem-pro-unified](https://github.com/LianXia233/modem-pro-unified)
（单一顶层包 `modem-pro`：Rust 守护进程 `modemd` 内置 QMI/MBIM 拨号 + netifd 协议
+ ucode/JS 世代 LuCI 前端）。该配置完全取消 QModem 模组管理：
Next 现代前端、Classic 传统 LuCI 双配置，以及通用管理界面
`luci-app-qmodem-generic` 均不编入。

范围界定：仅 H5000M 新增，现有 `H5000M-qmodem-next` / `H5000M-qmodem` 两套
配置保持不变，AP3000M 与 X86 维持现状（AP3000M 已于同日先行获得同类配置）。

构建复用既有 modem-pro 通路：`WRT_VARIANT` 由配置名后缀 `-modem-pro` 推导，
`sms`/`qmodem` 相关符号由 `Config/MODEM-PRO.txt` 统一禁用，Rust 后端走宿主
rustup 直编（`MODEM_PRO_HOST_RUST=1`），跳过 feeds 的 rust/host 源码编译。

自动构建策略：新配置仅加入 `WRT-BUILD` 手动可选列表，不纳入 `MTK-AUTO` 每日定时矩阵。

### 改动

- `Config/H5000M-modem-pro.txt`：新增。H5000M 机型配置（MT7986 filogic 平台、
  `CONFIG_TARGET_DEVICE_mediatek_filogic_DEVICE_hiveton_h5000m=y`、内核调整、
  `luci-app-h5000m-fancontrol`），内容与 `Config/H5000M-qmodem.txt` 对齐；
  模组方案差异全部由 `Config/MODEM-PRO.txt` 承载，不在此文件重复。
- `.github/workflows/WRT-BUILD.yml`：手动入口 `options` 追加 `H5000M-modem-pro`
  （置于 H5000M 两个 QModem 变体之后）。
- `README.md`：Modem Pro 方案说明由「AP3000M 专属」改为 H5000M / AP3000M 双机型，
  对比表增加机型覆盖行、明确取消 Next / 传统 LuCI 双前端，同步工作流说明与手动构建指引。
- `CHANGELOG.md`：本条目。

无需改动的部分（复用既有通路，已逐项核对）：

- `.github/workflows/WRT-CORE.yml`：`*-modem-pro` 变体分支、`MODEM_PRO_HOST_RUST=1`
  注入、「Seed Modem-Pro Config」「Setup Host Rust Toolchain」两步、`MODEM-PRO.txt`
  变体文件选择均按后缀匹配，`H5000M-modem-pro` 直接命中；`H5000M-*` 机型名映射亦已存在。
- `Scripts/Packages.sh`：`*-modem-pro` 门控拉取并注册 `modem_pro` 本地 feed 的逻辑不变。
- `Scripts/Settings.sh` / `Scripts/Handles.sh`：WiFi7 参数与在线升级指纹均按
  `*H5000M*` / `$WRT_CONFIG` 匹配，新配置自动获得 H5000M 专属默认值。
- `index.html`：发布落地页按 tag 子串识别 `modem-pro` 变体与 `H5000M` 机型，
  新 tag（`H5000M-modem-pro-...`）无需额外适配。

### 验证

- 新增配置文件为 UTF-8 + LF 行尾（`.gitattributes` 强制）。
- `WRT-BUILD.yml` 通过 YAML 语法校验。
- 端到端编译待手动 `workflow_dispatch` 触发 `WRT-BUILD` 选择 `H5000M-modem-pro` 完成。

## [2026-10-20] AP3000M 新增 Modem Pro 统一模组方案配置（独立编译目标）

### 背景

为 AirPi AP3000M 增加一套与现有 QModem 配置并列、完全独立的编译目标，
引入第三方模组管理栈 [LianXia233/modem-pro-unified](https://github.com/LianXia233/modem-pro-unified)
（单一顶层包 `modem-pro`：Rust 守护进程 `modemd` 内置 QMI/MBIM 拨号 + netifd 协议
+ ucode/JS 世代 LuCI 前端）。该配置完全取消 QModem 模组管理：
Next 现代前端、Classic 传统 LuCI 双配置，以及通用管理界面
`luci-app-qmodem-generic` 均不编入。

范围界定：仅 AP3000M 新增，现有 `AP3000M-qmodem-next` / `AP3000M-qmodem` 两套
配置保持不变，H5000M 与 X86 维持 QModem 现状。

Rust 后端构建路径：采用宿主 rustup 直编（`MODEM_PRO_HOST_RUST=1`），复用 CI 已为
AP3000M 准备的 rustup + `aarch64-unknown-linux-musl` 工具链交叉编译，跳过 feeds 的
rust/host 源码编译（否则会触发 1~2 小时 rustc + LLVM 源码编译）。

自动构建策略：新配置仅加入 `WRT-BUILD` 手动可选列表，不纳入 `MTK-AUTO` 每日定时矩阵。

### 改动

- `Config/MODEM-PRO.txt`：新增。启用 `modem-pro` 与 `MODEM_PRO_HOST_RUST`，
  显式禁用 QModem 全套组件（`qmodem` / `luci-app-qmodem-next` / `luci-app-qmodem` /
  `luci-i18n-qmodem-zh-cn` / `luci-app-qmodem-generic` / 短信栈），并门控启用
  `input-support`（USB 串口内核模块依赖链）。
- `Config/AP3000M-modem-pro.txt`：新增。AP3000M 机型配置（MT7981B 平台、WiFi 驱动、
  风扇控制），并修正游离的 `kmt7981-firmware=n` 行与现有 AP3000M 配置对齐。
- `Scripts/Packages.sh`：仅在 `*-modem-pro` 配置时拉取 modem-pro-unified 并整理为
  规范 feed 结构（feed 根 `../modem-pro-feed` 下放 `modem-pro/` 子目录），
  以 `src-link modem_pro` 注册，避免 `scan.mk` 路径截断与 core package 冲突。
- `.github/workflows/WRT-CORE.yml`：
  - 变体识别新增 `*-modem-pro` 分支，注入 `WRT_VARIANT=modem-pro` 与
    `MODEM_PRO_HOST_RUST=1`；
  - 新增「Seed Modem-Pro Config (Before Feeds Scan)」步骤，在 feeds 包元数据扫描
    **之前**写入 `.config` 开关，避免扫描误把 feeds 的 rust/host 记为构建依赖；
  - 新增「Setup Host Rust Toolchain (Modem-Pro)」步骤，安装 rustup 与
    `aarch64-unknown-linux-musl` target；
  - 变体文件选择逻辑：`modem-pro → MODEM-PRO.txt`。
- `.github/workflows/WRT-BUILD.yml`：手动入口 `options` 追加 `AP3000M-modem-pro`。
- `index.html`：发布落地页新增 `modem-pro` 变体筛选按钮、`badge-modem-pro` 徽章样式、
  tag 解析（`modem-pro` → 统一版）与描述文案分支。
- `README.md` / `CHANGELOG.md`：同步文档。

### 验证

- 全部新增/改动配置文件均为 LF 行尾（`.gitattributes` 已强制）。
- `WRT-CORE.yml` / `WRT-BUILD.yml` 通过 YAML 语法校验；`Packages.sh` 通过 shell 语法校验。
- 端到端编译待手动 `workflow_dispatch` 触发 `WRT-BUILD` 选择 `AP3000M-modem-pro` 完成。

## [2026-10-18] miniupnpd 2.3.11 修复独立复验：补丁链整链通过（含 900 补丁）

### 背景

224ba16b0 推送后尚无构建类 run 覆盖，本次对修复做独立复现验证，
不采信提交自述，全部结论来自本地实测。

### 验证方法与结果

1. 源码真实性：下载 miniupnpd 上游 2.3.11 发布包
   （miniupnpd_2_3_11/miniupnpd-2.3.11.tar.gz），sha256 与 feed
   Makefile 的 PKG_HASH 一致（91994b12...c48678）。
2. 030 吸收确认：2.3.11 的 upnpsoap.c 第 421 行为
   `if (GETFLAG(ALLOWPRIVATEIPV4MASK))`（无 `!`），与删除 030 的
   前提一致，无功能损失。
3. 新版 040 独立干跑：纯净 2.3.11 源码上 `patch -p1 --dry-run`，
   12/12 文件零 offset、零 fuzz、零 FAILED。
4. 整链复现（CI 实际顺序 010 → 040 替换版 → 900）：
   - 010：3 hunk 成功（offset 4/66/84 行）；
   - 040 替换版：全部 hunk 成功（相对 010 有小 offset，零 FAILED）；
   - 900-miniupnpd-format-xml-to-make-some-app-happy.patch：
     33 hunk 全部成功（2 个 fuzz 2，最大 offset +231 行）。
     注意失败 run 在 030 即中断，040/900 从未在 CI 中被尝试，
     属未验证区；本次实测可通过，不存在下一个断点。
5. 补充核对：新旧 040 补丁文件覆盖 12/12 一致；仓库版补丁为纯 LF；
   WRT-CORE.yml 通过 yaml.safe_load；MTK-AUTO / OWRT-ALL / WRT-BUILD
   均 `uses: ./.github/workflows/WRT-CORE.yml`，修复一处覆盖全部入口。

### 排错记录

900 补丁干跑时 upnpsoap.c 的 hunk #1/#2 无输出行，一度疑似被静默
跳过。实打应用后确认 beforebody 已正确插入 \r\n——该现象系
GNU patch 2.7.6 对零 offset 的 hunk 不打印 succeeded 行所致，
非补丁丢失。

### 待办

224ba16b0 之后仍无构建 run，CI 端到端确认待下一次定时构建
（MTK-AUTO / OWRT-ALL）或手动 workflow_dispatch 完成。

## [2026-10-17] 修复 miniupnpd 2.3.11 补丁链断裂：移除过时 030，刷新 040 适配新版

### 背景

删掉 020-descr-filter-fix.patch 后推送的 run #102（OWRT-ALL，4e881f7）中，
X86-qmodem 与 X86-qmodem-next 两个 job 依旧在「Compile Firmware」失败，
卡点从 020 后移到 030-allow-private-fix.patch。

### 根因

miniupnpd 2.3.11（immortalwrt/packages dd29469e22 合入）相对补丁基线
2.3.x 旧版发生两处结构性变动，feed 补丁逐一失效：

1. **030-allow-private-fix.patch**（1 hunk）：
   改的是 `GetExternalIPAddress` 中 `!GETFLAG(ALLOWPRIVATEIPV4MASK)` →
   `GETFLAG(ALLOWPRIVATEIPV4MASK)` 的条件反转。经比对 miniupnpd 上游
   2.3.11 tag（miniupnpd_2_3_11）`upnpsoap.c`，该 fix 已被上游吸收
   （第 421 行即无 `!` 的正确写法），补丁 `-` 行找不到匹配，
   `Hunk #1 FAILED at 370`，删除无功能损失。
2. **040-improve-logging.patch**（12 hunk，默认 fuzz=2 下 4 个失败）：
   - hunk #3/#4（print_usage 文案）：2.3.11 将 print_usage 前移至
     main() 之前（约 1309 行），而 patch 搜索起点在 init() 之后的
     旧位置（约 2206 行），向后搜索永远匹配不到；
   - hunk #6/#7（HTTP/HTTPS listening 日志）：2.3.11 在
     `v.port = listen_port;` 与 syslog 之间插入 `ENABLE_NFQUEUE`
     三行，超出 GNU patch 默认 fuzz=2 容忍度。
   该补丁仍是有效下游定制（SSDP 日志 INFO→DEBUG 降噪、启动横幅重写、
   secure_mode/PCP 第三方映射警告、usage 文案），直接删除有功能损失，
   必须刷新而非移除。

### 修复

- `.github/workflows/WRT-CORE.yml`：Update Feeds 步骤追加两段 workaround：
  1. 删除已被上游吸收的 `030-allow-private-fix.patch`；
  2. 用仓库内重新生成的
     `Scripts/patches/miniupnpd-040-improve-logging-2.3.11.patch`
     原地替换 `040-improve-logging.patch`。新补丁基于 miniupnpd 上游
     2.3.11 tag 源码重新生成，覆盖原补丁全部 12 个文件，已本地
     `patch -p1` 严格验证：12/12 文件零 offset、零 fuzz、零 FAILED。
- `Scripts/patches/miniupnpd-040-improve-logging-2.3.11.patch`：新增。
- `.gitattributes`：补充 `*.patch text eol=lf`。

上游刷新这两个补丁后可移除本 workaround。

### 验证

推送后手动 workflow_dispatch 触发 OWRT-ALL，确认 miniupnpd
（nftables/iptables 双变体）通过、Compile Firmware 步骤完成。

## [2026-10-17] 修复全平台编译中断：移除 immortalwrt/packages 中过时的 miniupnpd 补丁

### 背景

10-17 凌晨的 MTK-AUTO / OWRT-ALL 全部 6 个 job（H5000M/AP3000M 各两个变体 +
X86 两个变体）在「Compile Firmware」步骤失败，前一日（10-16 合并前）构建正常。

### 根因

immortalwrt/packages 于 2026-10-16 03:02 UTC 执行「Merge Official Source」（dd29469e22），
将 openwrt/packages 上游 10-07 的 miniupnpd 2.3.11 升级合入。feed 自带的
`net/miniupnpd/patches/020-descr-filter-fix.patch`（权限行解析器重写）基于 2.3.9
编写，2.3.11 的 `upnppermissions.c/h` 已发生变动，导致 7 个 hunk 中 5 个
apply 失败、prepare 阶段即中断，所有平台的 miniupnpd(nftables) 编译失败并级联
到 `make world` 退出。

经比对 miniupnpd 2.3.11 官方源码确认：该补丁的全部改动（`get_sep`/`get_ushort`/
`get_range`/`iseol` 解析器重写、`read_permission_line` 的 `const char *` 签名）
均已被上游吸收，补丁完全过时，删除无功能损失。

### 修复

- `.github/workflows/WRT-CORE.yml`：Update Feeds 步骤后增加 workaround，
  若存在 `feeds/packages/net/miniupnpd/patches/020-descr-filter-fix.patch`
  则删除之。三个入口 workflow（MTK-AUTO / OWRT-ALL / WRT-BUILD）均复用
  WRT-CORE，一处修复全覆盖。上游刷新补丁后可移除该 workaround。

### 验证

推送后手动 workflow_dispatch 触发 MTK-AUTO 与 OWRT-ALL，观察 Compile Firmware
步骤通过、固件产物生成。

## [2026-10-11] 修复 qmodem 全链失选：input-support 是 ImmortalWrt 特性门控依赖，不可移除

### 背景

上午的核对提交（b9d4531）误判 `input-support` 为冗余依赖并予以移除，导致当晚
8 个固件变体的 `qmodem`、`luci-app-qmodem(-next/-generic)` 及整条 select 链
（tom_modem / modem_scan / qmodem-settings / qmodem-seal / libqmodem-sms /
coreutils / coreutils-stat / jq / xxd / usbutils / usbids / ndisc6 /
kmod-usb-acm / kmod-usb-serial-qualcomm / usbmuxd / libevdev / libsodium /
libudev-zero 等 27 包）全部未进固件。

### 根因

ImmortalWrt master 已引入 `package/system/hardware-support` **特性门控机制**
（audio-support / video-support / input-support / dvb-support 等 feature-gate 包）：
input/HID/USB 串口等大量内核模块与用户态包在生成的 Kconfig 中
`depends on PACKAGE_input-support`（本地实测：kmod-bluetooth、kmod-hid、
kmod-input-evdev、kmod-uhid、bluez、hidapi、usbip 等 20+ 符号）。该依赖是
**内核模块生态的门控**，不体现在 QModem 仓库任何 Makefile 中，因此此前
"上游全树搜索无 input-support → 冗余" 的判断是错误的——2026-10-04 #23 的修复
本就是为此。移除 `CONFIG_PACKAGE_input-support=y` 后：

1. qmodem 硬依赖的 `kmod-usb-acm` / `kmod-usb-serial-qualcomm` 被 Kconfig 隐藏；
2. `qmodem` 符号不可见，输入的 `=y` 被 defconfig 丢弃；
3. 被 qmodem `select` 的全部组件回落为 n，依赖 +qmodem 的两个 LuCI 前端
   （含 luci-app-qmodem-generic，其 DEPENDS 为 +luci-base +qmodem）级联消失。

已排除的干扰因素（对照 run 38008945743 vs 38132979782 前日构建日志）：
immortalwrt 基线 305089f→11152dd 仅含目标驱动补丁；两日 Kconfig 递归依赖
错误（qt5base / squeezelite / mihomo）与依赖缺失告警逐行一致，均非本因。

### 变更

- `Config/QMODEM.txt` / `Config/QMODEM-NEXT.txt`：恢复
  `CONFIG_PACKAGE_input-support=y`，注释改写为特性门控机制的真实解释；
  保留 generic QMI 驱动修正（qmodem_INCLUDE_generic-qmi-wwan）与
  USE_TOM_CUSTOMIZED_QUECTEL_CM / INCLUDE_SEAL 显式声明。

### 验证

- OWRT-ALL TEST 构建（run 38132979782，临时 debug 步骤直接输出 defconfig 结果）：
  X86-qmodem / X86-qmodem-next 两 job 全部恢复
  `qmodem=y`、`luci-app-qmodem=y`、`tom_modem/modem_scan/libqmodem-sms/
  kmod-usb-acm/kmod-usb-serial-qualcomm/coreutils/jq/xxd/usbutils/ndisc6=y`；
  同时 `kmod-usb-net-qmi-wwan=y` 且 `kmod-qmi_wwan_f/_q/_s` 未选中
  （generic QMI 修正与门控修复互不干扰）；
- 验证后已移除 WRT-CORE 临时 debug 步骤。

### 变更文件

- `Config/QMODEM.txt`
- `Config/QMODEM-NEXT.txt`
- `.github/workflows/WRT-CORE.yml`（临时 debug 步骤：已加已撤）
- `CHANGELOG.md`

## [2026-10-11] 修复 QMI 驱动选择符号失效 + 清理失效 qmodem 补丁脚本

### 背景

对照上游 FUjr/QModem（main @ c49654efc，3.4.0_rc3）核对 2026-10-10 Release 的
config-export 与固件 manifest，发现四项问题：

1. `Config/QMODEM.txt` 的 `luci-app-qmodem_INCLUDE_generic-qmi-wwan` 等符号在上游
   不存在（上游 964d8dd32 把 QMI 驱动 choice 挂在 qmodem 主包：
   `PACKAGE_qmodem_INCLUDE_*`），defconfig 静默丢弃后 choice 落到上游默认 vendor——
   legacy 与 next 两个变体固件同时装了 kmod-qmi_wwan_f/_q/_s 与
   kmod-usb-net-qmi-wwan，与"避免厂商/NSS 驱动冲突"的意图相反；
2. `luci-app-qmodem_USE_TOM_CUSTOMIZED_QUECTEL_CM` 符号名同样无效，仅因 choice
   默认值碰巧一致未出事；
3. 上游 main 全树已无 input-support 依赖（2026-10-04 的修复针对的是当时的上游
   状态），`CONFIG_PACKAGE_input-support=y` 已变成冗余安装；
4. 上游已把 +qmodem-sipd 从 sms-forwarder-next 的 DEPENDS 降级为 PKG_RECOMMENDS
   （NEXT 固件 manifest 无 qmodem-sipd，libwebsockets 冲突消失），`FIX_QMODEM_VOIP_DEP`
   的 grep 误命中 RECOMMENDS 行但 sed 不生效，只会输出误导性的 "removed" 日志。

### 变更

- `Config/QMODEM.txt` / `Config/QMODEM-NEXT.txt`：改用有效符号
  `qmodem_INCLUDE_generic-qmi-wwan=y`（next 变体首次显式固定 generic QMI）、
  `qmodem_USE_TOM_CUSTOMIZED_QUECTEL_CM=y`、`qmodem_INCLUDE_SEAL=y`，
  移除 input-support 行并同步更新注释；
- `Config/GENERAL.txt`：清理三行无效的 luci-app-qmodem_INCLUDE_* 注释；
- `Scripts/Packages.sh`：删除 FIX_QMODEM_VOIP_DEP 函数及调用（上游已自行消解，
  脚本实际未修改任何文件）；FIX_QMODEM_VERSION 保留作上游版本格式回退（-rc.N）保护。

### 验证

- 上游 main 全树 grep 无 input-support；sms_forwarder_next DEPENDS 实测为
  `+tom_modem +jq +curl +ucode +ucode-mod-ubus +ucode-mod-uci`；
- 2026-10-10 H5000M 两变体 Release config-export/manifest 实证 vendor 驱动三件套
  在固件中（本次修复对象）；
- OWRT-ALL TEST 构建（run 38089546420）两 job 全部 success，修复后 Packages.sh
  无误导日志、feed 注册正常；
- 本地 ImmortalWrt master 全新树按 CI 同构流程（feeds install + qmodem src-link
  feed + X86-qmodem / X86-qmodem-next 配置拼接 + defconfig）复现验证，两变体均：
  `qmodem_INCLUDE_generic-qmi-wwan=y` 生效、`kmod-qmi_wwan_f/_q/_s` 全部 not set、
  `qmodem_USE_TOM_CUSTOMIZED_QUECTEL_CM=y` 生效、qmodem 主包 / 前端 /
  qmodem-settings / qmodem-seal（next 变体另含 qmodem-smsd / sms-forwarder-next）
  全部 =y。

### 变更文件

- `Config/QMODEM.txt`
- `Config/QMODEM-NEXT.txt`
- `Config/GENERAL.txt`
- `Scripts/Packages.sh`
- `CHANGELOG.md`

## [2026-10-04] 修复 qmodem 主包与 LuCI 前端仍未进固件：补上 input-support 依赖

### 背景

feed（src-link）方式集成后，`tom_modem`、`libqmodem-sms`、`sms-forwarder-next`、
`sms-tool_q` 等已成功编译进固件，但 `qmodem` 主包、`luci-app-qmodem-next` /
`luci-app-qmodem` 及 `qmodem-settings` / `qmodem-smsd` 仍缺失。根因：qmodem 各 LuCI
应用与主包的 Kconfig 均声明 `depends on PACKAGE_input-support`（LuCI 的 USB 输入设备
支持包），而 `Config/QMODEM*.txt` 未启用它，导致这些符号在 defconfig 阶段被 Kconfig
静默丢弃，即便配置中显式写了 `=y` 也不生效。

### 变更

- `Config/QMODEM-NEXT.txt`：新增 `CONFIG_PACKAGE_input-support=y`；
- `Config/QMODEM.txt`：新增 `CONFIG_PACKAGE_input-support=y`（传统前端同样依赖）。

本地复现验证：启用 input-support 后重新 defconfig，`CONFIG_PACKAGE_qmodem=y`、
`CONFIG_PACKAGE_luci-app-qmodem-next=y`、`CONFIG_PACKAGE_qmodem-smsd=y`、
`CONFIG_PACKAGE_qmodem-settings=y` 全部恢复（后三者由 luci-app-qmodem-next 的
`select` 自动拉起）。

### 变更文件

- `Config/QMODEM-NEXT.txt`
- `Config/QMODEM.txt`
- `CHANGELOG.md`

## [2026-10-04] 修复 qmodem LuCI 前端仍未编译进固件：QModem 移出 package/ 避免 core 包冲突

### 背景

2026-10-03 以 src-link 注册 qmodem feed 后，后端组件（quectel-CM-5G-M 等）已进入固件，
但 `luci-app-qmodem` / `luci-app-qmodem-next` 等 LuCI 前端包仍在固件 manifest 中缺失。
根因：`UPDATE_PACKAGE "qmodem"` 仍把克隆目录放在 `package/QModem/`，OpenWrt 主包扫描
（package/Makefile 的 `builddirs`）先于 feed 注册命中 `package/QModem/application/*`、
`package/QModem/luci/*` 下的 Makefile，把 `luci-app-qmodem` / `qmodem` / `qmodem-seal`
等提前注册为 core package；随后 `feeds install` 对同名包报
`WARNING: Not overriding core package 'luci-app-qmodem'; use -f to force` 并跳过链接，
`CONFIG_PACKAGE_luci-app-qmodem*` 等符号在 defconfig 阶段被静默丢弃。

### 变更

- `Scripts/Packages.sh`：`REGISTER_QMODEM_FEED` 开头新增目录搬移——若 `package/QModem`
  存在且工作区根尚无 `QModem`，先 `mv -f ./QModem ../QModem` 把克隆目录移出 `package/`，
  再以 `src-link qmodem` 注册 feed；`QMODEM_DIR` / `QMODEM_ABS` 同步指向 `../QModem`，
  使主包扫描不再提前抢注同名包，`feeds install -a -p qmodem` 可正常把所有二级目录包
  链接到 `package/feeds/qmodem/`；
- 同步修正 `FIX_QMODEM_VERSION`（`version.mk`）与 `FIX_QMODEM_VOIP_DEP`
  （`sms_forwarder_next/Makefile`）的路径为 `../QModem/...`。

### 变更文件

- `Scripts/Packages.sh`
- `CHANGELOG.md`

## [2026-10-03] 修复 qmodem 未编译进固件：改为 OpenWrt feed（src-link）方式集成

### 背景

qmodem（FUjr/QModem）此前一直未进入固件。根因：该仓库按 OpenWrt feed（src-git）设计，
顶层没有 Makefile，包分散在 `application/`、`luci/`、`driver/` 等二级目录；而 Packages.sh
仅把仓库克隆到 `package/QModem/`，OpenWrt 的包扫描（package/Makefile 的 `builddirs`）
只认含 Makefile 的一级子目录，导致 `luci-app-qmodem` / `luci-app-qmodem-next` / `qmodem` /
`sms-forwarder-next` 等配置符号在 defconfig 阶段不存在，配置被静默丢弃。

### 变更

- `Scripts/Packages.sh`：`UPDATE_PACKAGE "qmodem" ...` 克隆后新增 `REGISTER_QMODEM_FEED`，
  将克隆目录以 `src-link qmodem` 追加进 feeds 配置（`feeds.conf` 优先于 `feeds.conf.default`），
  再增量执行 `feeds update qmodem && feeds install -a -p qmodem`，由 scripts/feeds 递归
  扫描二级目录并把各包链接到 `package/feeds/qmodem/`，仅影响 qmodem feed、不动其它 feed；
- 各包 Makefile 的 `include ../../version.mk` 相对路径在 feed 符号链接布局下仍指向 QModem
  根目录的 `version.mk`，无需改动；既有的 FIX_QMODEM_VERSION / FIX_QMODEM_VOIP_DEP
  修改的是克隆目录真实文件，对 feed 链接同样生效。

### 变更文件

- `Scripts/Packages.sh`
- `CHANGELOG.md`

## [2026-10-03] 修正 AP3000M 5G 硬件上限：AX 160MHz（移除 80MHz 降级）

### 背景

此前误以为 AP3000M（MT7981，WiFi6）5G 硬件上限为 80MHz，并在构建期默认降级为 `HE80`。
实际硬件 5G 支持 AX 160MHz。据此移除「160MHz → 80MHz 自动降级」逻辑，默认 160MHz 直接产出
`HE160`（AX）。

### 变更

- `Config/OWRT-DEFAULT.txt`：顶部「频宽上限」与 `WIFI_5G_WIDTH` 注释由「上限 80MHz、自动降级」
  改为「AP3000M（MT7981）5G 硬件上限为 160MHz（AX），默认即 160MHz 不降级」；
- `Scripts/Settings.sh`：删除 AP3000M 的「5G 频宽 >80MHz 时降级为 HE80」分支，WiFi6 分支直接
  产出 `HE${WIFI_5G_WIDTH}`（默认 HE160），注释同步修正；
- `Scripts/Handles.sh`：AP3000M EEPROM 注入段的 5G htmode 由「默认 HE80、仅 ≤80MHz 才映射」
  改为直接映射 `HE${WIFI_5G_WIDTH}`（默认 HE160）；
- `AP3000M-EEPROM/99-ap3000m-eeprom`：模板默认 `radio1` htmode 由 `HE80` 改为 `HE160`（注入时
  仍由 Handles.sh 以 `WIFI_5G_WIDTH` 覆盖，此处仅保持模板默认一致）；
- `README.md`：WiFi6 · AP3000M 频宽行由「硬件上限 80MHz 时自动降级」改为「5G 硬件上限 160MHz」。

### 变更文件

- `Config/OWRT-DEFAULT.txt`
- `Scripts/Settings.sh`
- `Scripts/Handles.sh`
- `AP3000M-EEPROM/99-ap3000m-eeprom`
- `README.md`

## [2026-10-03] 无线默认频宽按设备世代区分：AP3000M 走 AX（HE）、H5000M 走 BE（EHT）

### 背景

两组设备频宽取值一致（2.4G `40MHz`、5G `160MHz`），但无线世代不同：AP3000M 为
WiFi6（802.11ax，MT7981B），H5000M 为 WiFi7（802.11be，MT7986 + MT5700M）。
此前 2.4G 默认频宽未按世代正确区分：H5000M 2.4G 误用 AX（`HE40`），AP3000M 2.4G
误用 802.11n（`HT40`）。本次统一为「频宽取值相同、htmode 前缀按设备世代区分」——
AP3000M 2.4G / 5G 均用 `HE`（AX），H5000M 2.4G / 5G 均用 `EHT`（BE），同机两个频段
世代对齐。

### 变更

- `Config/OWRT-DEFAULT.txt`：顶部 htmode 前缀说明改为「WiFi6（AX）2.4G / 5G 均用 HE、
  WiFi7（BE）2.4G / 5G 均用 EHT」；WiFi6 2.4G 频宽注释由 `htmode=HT40` 改为 `htmode=HE40`
  （AX），WiFi7 2.4G 频宽注释由 `htmode=HE40` 改为 `htmode=EHT40`（BE）；`WIFI_2G_WIDTH`
  与 `WIFI_2G_WIDTH_WIFI7` 数值保持 `40`、5G 保持 `160` 不变，仅世代前缀区分；
- `Scripts/Settings.sh`：设备世代分支的 htmode 映射修正——
  - WiFi6（非 H5000M）分支：2.4G 由 `HT${WIFI_2G_WIDTH}` 改为 `HE${WIFI_2G_WIDTH}`（AX），
    5G 保持 `HE${WIFI_5G_WIDTH}`；
  - WiFi7（H5000M）分支：2.4G 由 `HE${WIFI_2G_WIDTH}` 改为 `EHT${WIFI_2G_WIDTH}`（BE），
    5G 保持 `EHT${WIFI_5G_WIDTH}`；
  - 对应注释同步更新。

### 变更文件

- `Config/OWRT-DEFAULT.txt`
- `Scripts/Settings.sh`
- `README.md`

## [2026-10-01] 修复 Config/OWRT-DEFAULT.txt 无线默认配置未区分 WiFi6 / WiFi7

### 背景

`Config/OWRT-DEFAULT.txt` 是全系固件「后台地址 / 后台密码 / 主机名 / Wi-Fi 及频宽国家码」
等默认配置的唯一来源。此前无线部分只有一套默认值，未区分设备 WiFi 世代：AP3000M 为
WiFi6（802.11ax，MT7981B），H5000M 为 WiFi7（802.11be，MT7986 + MT5700M），两者虽同为
双频设备（5G 频段上限均为 160MHz），但世代能力不同，htmode 前缀与默认配置应分开管理，
便于按世代调整加密 / 频宽等策略。

### 变更

- `Config/OWRT-DEFAULT.txt`：无线部分拆分为两节——
  - WiFi6 默认（无后缀，AP3000M 等 802.11ax）：SSID `OWRT` / 密钥 `12345678`、
    加密 `psk-mixed`（mixed WPA/WPA2 PSK (CCMP)）、2.4G `40MHz`（HT40）、
    5G `160MHz`（HE160，AP3000M 硬件上限 80MHz 时构建期自动降级）、国家 `CN`；
  - WiFi7 默认（`_WIFI7` 后缀，H5000M 等 802.11be）：SSID `OWRT` / 密钥 `12345678`、
    加密 `psk-mixed`、2.4G `40MHz`（HE40）、5G `160MHz`（EHT160，双频设备
    5G 上限同为 160MHz，320MHz 仅限 6GHz 频段不启用）、国家 `CN`；
- `Scripts/Settings.sh`：新增设备 WiFi 世代选择逻辑，`WRT_CONFIG` 含 `H5000M` 时
  启用 `_WIFI7` 后缀默认值（未填写回退 WiFi6 默认）；htmode 前缀按世代区分——
  WiFi6 2.4G 用 `HT`、5G 用 `HE`，WiFi7 2.4G 用 `HE`、5G 用 `EHT`；
  保留 AP3000M（MT7981）5G 频宽 80MHz 自动降级；
- `.github/workflows/WRT-CORE.yml`：Load Default Settings 步骤导出新增的
  `WRT_SSID_WIFI7` / `WRT_WORD_WIFI7` / `WIFI_ENCRYPTION_WIFI7` /
  `WIFI_2G_WIDTH_WIFI7` / `WIFI_5G_WIDTH_WIFI7` / `WIFI_COUNTRY_WIFI7` 默认值；
- `Scripts/Settings.sh`：修复 `files/etc/uci-defaults/10-wifi-defaults` 生成脚本
  误用未定义的 `WIFI_SSID` / `WIFI_WORD` 变量（导致 SSID / 密钥注入恒为兜底默认值），
  改为与配置文件一致的 `WRT_SSID` / `WRT_WORD`；
- `README.md`：默认参数表按 WiFi6（AP3000M）/ WiFi7（H5000M）分行展示频宽，
  加密策略描述修正为 `mixed WPA/WPA2 PSK (CCMP)`。

## [2026-09-30]

### 新增

- **显式默认配置文件 `Config/OWRT-DEFAULT.txt`**：后台管理地址（`192.168.10.1`）、后台密码提示（无）、Wi-Fi 名称/密钥（`OWRT` / `12345678`）、加密策略（`psk-mixed`，WPA/WPA2 混合）、2.4G 频宽（`40MHz`）、5G 频宽（`160MHz`，AP3000M 硬件上限 80MHz 时构建期自动降级）、国家/地区码（`CN`）、主机名（`OWRT`）、Web 主题（`aurora`）、时区（`CST-8` / `Asia/Shanghai`）等局域网、无线与系统出厂参数统一由该文件管理，修改默认参数只需编辑它，无需改动脚本或工作流
- **配置文件易用性优化**：`Config/OWRT-DEFAULT.txt` 按「后台管理 / 系统标识 / Wi-Fi 无线 / 国家与时区」分区组织，每个配置项均附作用说明、取值格式、可选项与注意事项，顶部给出自定义方法（直接改文件即可；工作流 `inputs` 显式传入的值优先）与文件规范（UTF-8、LF 行尾、键名规则），用户可直接照注释修改

### 变更

- `Config/OWRT-DEFAULT.txt` — 新增上述显式默认配置（`WRT_IP` / `WRT_PW` / `WRT_SSID` / `WRT_WORD` / `WIFI_ENCRYPTION` / `WIFI_2G_WIDTH` / `WIFI_5G_WIDTH` / `WIFI_COUNTRY` / `WRT_NAME` / `WRT_THEME` / `WRT_TIMEZONE` / `WRT_ZONENAME`）
- `.github/workflows/WRT-CORE.yml` — 新增「Load Default Settings」步骤，从 `Config/OWRT-DEFAULT.txt` 加载全部 12 项默认参数并写入 `GITHUB_ENV`，工作流 `inputs` 显式传入的值优先；`WRT_THEME` / `WRT_NAME` 等 `inputs` 改为可选（未传入时读取配置文件默认值）；修复 `inputs` 中 `WRT_SSID` / `WRT_WORD` 重复定义及误删的 `WRT_REPO` / `WRT_BRANCH` 声明；修复 TEST 分支死代码（`Custom Settings` 中 `WRT_CONFIG` 字符串匹配改为 `WRT_TEST == "true"`）
- `Scripts/Settings.sh` — 默认时区由配置文件的 `WRT_TIMEZONE` / `WRT_ZONENAME` 驱动（带兜底默认值 `CST-8` / `Asia/Shanghai`）
- `.github/workflows/MTK-AUTO.yml`、`.github/workflows/OWRT-ALL.yml`、`.github/workflows/WRT-BUILD.yml` — 移除硬编码的 `WRT_SSID` / `WRT_WORD` / `WRT_IP` / `WRT_PW`，改由核心工作流从默认配置文件读取
- `Scripts/Settings.sh` — 加密策略由配置驱动（`psk-mixed`，MTK 闭源栈自动追加 `+ccmp`）；新增首次启动脚本 `files/etc/uci-defaults/10-wifi-defaults` 生成，强制覆盖国家码、2.4G/5G 频宽（HT40 / HE160，AP3000M 降级 HE80）、SSID、加密与密钥
- `Scripts/Handles.sh` — HomeProxy 目录查找深度由 `maxdepth 1` 修正为 `2`（viking feed 克隆为 `./packages/luci-app-homeproxy`）；AP3000M EEPROM 注入增加机型门控，仅 `WRT_CONFIG` 含 `AP3000M` 时执行，并按 `WIFI_5G_WIDTH` 驱动 5G 频宽降级；argon 主题与 mini-diskmanager 路径由硬编码改为 `find` 定位
- `Config/X86-qmodem-next.txt`、`Config/X86-qmodem.txt` — LF 归一化（移除 CRLF）
- `.gitattributes` — 追加 `*.py` / `*.uc` 的 LF 强制规则

### 修复

- 调用方工作流传参未声明 input（`WRT_REPO` / `WRT_BRANCH`）与重复 input（`WRT_SSID` / `WRT_WORD`）导致的潜在校验失败
- HomeProxy 数据预置因查找深度不足而整体跳过（viking feed 结构下实际位于两级子目录）
- x86 / H5000M 构建误带 AP3000M EEPROM 校准资产

## [2026-09-29]

### 修复

- **`luci-app-h5000m-netmode` 打包失败导致 MTK-AUTO #100 与 OWRT-ALL #76 共 6 个 job 全灭**（`672ae73`）：今日（09-29）两个定时构建的 6 个 job（H5000M / AP3000M / X86 × qmodem / qmodem-next）全部在 `Compile Firmware` 步骤失败，报 `make[3]: *** [feeds/luci/luci.mk:408: bin/packages/<arch>/base/luci-app-h5000m-netmode-1.8.5-r7.apk] Error 2` 与 `Process completed with exit code 2`。与内核、工具链、feeds 拉包无关，根因在插件仓库：`luci-app-h5000m-netmode` 后端重写为 Rust crate 后保留 `src/`（Rust 源码）且**没有 `src/Makefile`**，而 `feeds/luci/luci.mk` 两个分支判定条件不一致——`Build/Compile` 依据 `$(wildcard ${CURDIR}/src/Makefile)`（要求有 Makefile），`Package/.../install` 依据 `$(wildcard ${CURDIR}/src)`（只要目录存在）。于是 Compile 被跳过、`ipkg-install` 目录永不生成，install 阶段却仍执行 `Build/Install/Default`，对顶层没有 Makefile 的构建目录执行 `make ... install`，报 `*** No rule to make target 'install'.  Stop.` 并以 exit code 2 退出（本地复现一致），进而 `package/Makefile:255` → `toplevel.mk:268` 中断整个 `world` 编译。`src/` 由插件 `c68ac211`（2026-09-28）引入，9-27 的 #99 / #75 尚且成功，9-29 是首个带 `src/` 的构建。已在克隆该插件后新增 `FIX_H5000M_NETMODE_SRC` 删除 `src/`：真正被打进包的是 `root/`（预编译 ELF 本就在 `root/usr/sbin/` 下）、`htdocs/` 与 `po/`，产物不受影响；且 buildroot 内没有 Rust 工具链，本来就不该在构建机编译它。

### 变更文件

- `Scripts/Packages.sh` — 新增 `FIX_H5000M_NETMODE_SRC`（克隆 `luci-app-h5000m-netmode` 后移除无 Makefile 的 `src/` 目录）
- 上游根治：插件仓库 `LianXia233/luci-app-h5000m-netmode` 已补 `src/Makefile`（`94eb1a5`），空 `compile` / `clean` + `install` 拷贝已发布 ELF，两处修复互不冲突，下游 workaround 可保留或移除

## [2026-09-25]

### 修复

- **sing-box 过时补丁导致构建失败**：今日（09-24）OWRT-ALL 与 MTK-AUTO 两个定时构建同时 `failure`，首个失败步骤均为「编译固件」。根因为 `Scripts/Packages.sh` 克隆的 viking feed（`VIKINGYFY/packages`）中 sing-box 自带 `patches/100-fix-dns-tcp-close.patch` 与 `1.15.0_alpha8` 源码上下文不匹配（补丁引入的上游从未合入的 `HandleStreamDNSConnection`，而源码仍是 `HandleStreamDNSRequest`），`Build/Prepare` 阶段应用补丁报 `Patch failed!` 并 `Error 1`，整个固件编译中断。上游 `immortalwrt/packages` 的 sing-box 根本不携带该补丁也能正常构建，故判定为可安全移除的过时补丁。已在克隆 viking feed 后新增 `FIX_SINGBOX_STALE_PATCH`：仅当补丁内容含旧版标记 `HandleStreamDNSConnection` 时移除，若 VIKINGYFY 后续刷新补丁则自动跳过、不误删。

### 变更文件

- `Scripts/Packages.sh` — 新增 `FIX_SINGBOX_STALE_PATCH`（克隆 viking feed 后清理过时 sing-box 补丁）

## [2026-09-10]

### 修复

- **QModem 包版本号非法导致构建失败**（`9d7b145`）：今日（09-10）OWRT-ALL 与 MTK-AUTO 共 6 个 job（3 目标 × qmodem / qmodem-next 两变体）全部在 `Compile Firmware` 步骤失败，报 `ERROR: package/QModem/application/{libqmodem-sms, sms-tool_q} failed to build`。根因与编译、工具链、内核补丁无关：`Scripts/Packages.sh` 克隆的 QModem feed（`FUjr/QModem`）共享 `version.mk` 声明 `QMODEM_VERSION:=3.4.0-rc.3`，OpenWrt 新版 apk 打包器不接受 `-rc.N`——版本串 `3.4.0-rc.3-r1` 被 `apk mkpkg` 判为非法（Error 99），两个启用包（libqmodem-sms / sms-tool_q）打包失败即终止整个固件构建，两变体全灭。已在克隆 feed 后新增 `FIX_QMODEM_VERSION`：将 `X.Y.Z-rc.N` 改写为 apk 合法的 `X.Y.Z_rcN`（`3.4.0-rc.3` → `3.4.0_rc3`）；QModem 各包源码均内嵌 feed 仓库 `src/`，无版本化下载依赖，仅影响版本元数据；上游若已改合法则自动跳过。

### 变更文件

- `Scripts/Packages.sh` — 新增 `FIX_QMODEM_VERSION`（克隆 QModem 后改写共享版本号）

## [2026-08-31]

### 修复

- **AP3000M 编译失败：预编译相对路径 + 失败回退判定失效**（`39960f0`）：`MTK-AUTO` 中 `AP3000M-qmodem` 与 `AP3000M-qmodem-next` 自 8 月 29 日起稳定在 `Compile Firmware` 步骤失败，报 `ERROR: package/luci-app-airpi-fancontrol failed to build`；同 run 中同为 filogic 平台的 H5000M 两个配置均构建成功。与依赖缺失、语法错误、ImmortalWrt 上游源码无关，是三处脚本缺陷叠加：
  - **交叉链接器使用了相对路径**：`Prebuild AirPi Rust Binary` 步骤以 `find ./staging_dir` 取得 `./staging_dir/toolchain-.../aarch64-openwrt-linux-musl-gcc`，随后脚本 `cd` 进 crate 目录执行 `cargo build`；cargo 按调用时的 CWD 解析 `CARGO_TARGET_<TRIPLE>_LINKER`，实际去找 `<crate>/./staging_dir/...`，必然 `linker ... not found`，预编译以 exit 101 失败。已改为 `find "$(pwd)/staging_dir"` 并追加 `readlink -f` 归一化，同时优先精确匹配 `aarch64-openwrt-linux-musl-gcc`，避免 `head -1` 命中带版本号后缀的变体。
  - **失败回退判定失效（致命放大器）**：该步骤用 `if ( set -e ... ); then` 承载整段逻辑，但 bash 在 `if` 条件求值上下文中会忽略 `errexit`——`cargo` 失败后脚本继续往下执行，`if` 最终取**最后一条命令**（`inject_airpi_prebuilt.py`，exit 0）的退出码，于是错误地注入 `AIRPI_PREBUILT:=1` 并打印「预编译完成」，步骤结论为 `success`。包 Makefile 的预编译分支随后 `INSTALL_BIN` 一个并不存在的二进制，直接失败。已改为 `set +e; ( ... ); RC=$?; set -e`，让 `errexit` 真正生效、退出码可被正确捕获。实测 `if ( set -e ... )`、函数 + `if f`、`( ... ) || RC=$?` 三种写法均会让 `errexit` 失效，只有先 `set +e` 再取 `$?` 有效。
  - **编译重试与诊断分支从不执行**：`Compile Firmware` 的 `set -o pipefail` 叠加 GitHub Actions `run` 默认的 `bash -e`，首次 `make` 失败即让整个步骤就地终止，既不会以 `V=s` 并行重试，也不会输出出错包注解，日志里只剩 `Process completed with exit code 2`，显著抬高定位成本。已改为 `set +e -o pipefail`。
- 另新增两道防御：`cargo` 退出 0 但产物缺失时同样判定为失败；包 Makefile 已被标记预编译而二进制不存在时，自动撤销注入并回退 `rust/host` 源码构建。

### 变更文件

- `.github/workflows/WRT-CORE.yml` — 链接器绝对路径化与 `readlink -f` 归一化、失败回退改为 `set +e` + `$?` 捕获、产物自检、预编译标记一致性兜底、编译步骤改 `set +e -o pipefail`

## [2026-08-29] 源码切换：H5000M / AP3000M 改用 ImmortalWrt 主线
### Changed
- MTK-AUTO 工作流中 H5000M / AP3000M 的 `SOURCE` 由 `VIKINGYFY/immortalwrt` 切换为 `immortalwrt/immortalwrt`，`BRANCH` 由 `owrt` 调整为 `master`；X86（OWRT-ALL）保持 `immortalwrt/immortalwrt` + `master` 不变。
- WRT-BUILD 手动编译默认源码/分支同步调整为 `immortalwrt/immortalwrt` + `master`。
- README.md / index.html：删除 H5000M、AP3000M 使用 VIKINGYFY `owrt` 分支的说明，统一描述为基于 ImmortalWrt 主线 `master` 分支；Release 标签示例由 `VIKINGYFY-owrt` 改为 `immortalwrt-master`；固件底包说明同步更新。
- 鸣谢保留 VIKINGYFY（OpenWRT-CI 编译框架），仅移除对其 immortalwrt 源码分支的依赖说明。



## [2026-08-29]

### 优化

- **编译缓存失效修复**（`2382aacb`）：工具链缓存键原先绑定源码 commit hash，上游一有提交即整体失效，加上 `ccache` 从未真正启用，导致每次都从零构建工具链。已将缓存键改为「目标平台 + 源码 + 分支」并补 `restore-keys` 前缀回退，新增独立的 `dl/` 下载缓存，启用 `CONFIG_CCACHE` 并将 `CCACHE_DIR` 指向被缓存目录（限 5G、开启压缩），同时移除 cache miss 时清空历史缓存的逻辑。实测 H5000M 命中缓存后编译由 **3h13m 降至 31m**。
- **编译超时保护**（`024aa52c`）：作业被平台 6 小时硬上限杀掉时，缓存的 post 保存步骤整段跳过，形成「超时 → 无缓存 → 下次继续冷编译 → 再超时」的死循环。已新增 `timeout-minutes: 345`（低于硬上限）、为两个缓存步骤开启 `save-always: true`，并把编译失败重试由 `make -j1 V=s` 改为 `make -j$(nproc) V=s`，避免单线程回退把几小时的编译拖过上限。
- **AirPi Rust 预编译，跳过 rust/host 构建（仅 AP3000M）**（`413bbf4d`）：`luci-app-airpi-fancontrol` 的守护进程由 Rust 编写，默认会走 OpenWrt 的 `rust/host` 从源码构建完整 Rust + LLVM 工具链，这是 AP3000M 比同为 filogic 的 H5000M 恒定慢约 2 小时、并多次撞破 6 小时上限的原因。已照搬上游 [luci-app-airpi3000m-fancontrol](https://github.com/LianXia233/luci-app-airpi3000m-fancontrol) 的 CI 做法：用 runner 自带的 rustup 配合源码树里已构建好的 aarch64 musl 交叉链接器直接 `cargo build --target aarch64-unknown-linux-musl`，再通过 `AIRPI_PREBUILT=1` / `AIRPI_PREBUILT_BIN` 交给包 Makefile，完全跳过 `rust/host` 构建；预编译失败会自动回退到源码构建并给出警告，不影响固件产出。
- **预编译注入失败安全回退**（`d1425db4`）：`AIRPI_PREBUILT` 的注入调用原先落在受保护子 shell 之外，一旦注入失败（例如上游 Makefile 版式变化导致锚点 `include $(TOPDIR)/rules.mk` 缺失）会让整个步骤失败、中断固件编译，与设计意图相反。已将注入调用移入受保护子 shell，失败时由外层 `if` 接管进入回退分支；同时把 `PKG_DIR` / `PREBUILT_DIR` 改为绝对路径，修正子 shell 内 `cd` 导致的相对路径失效。
- **AP3000M 专用插件按机型条件引入**（`413bbf4d`）：`luci-app-airpi-fancontrol` 与 `kmod-airpi-gpio-fan` 改为仅 `WRT_CONFIG` 含 `AP3000M` 时才克隆引入。该插件按 AP3000M 的 GPIO / PWM sysfs 路径 / 温度传感器探测顺序适配，H5000M 与 X86 用不到也不具备对应硬件依赖，无需再拉取扫描。

### 变更

- **源码切换：H5000M / AP3000M 改为 VIKINGYFY/immortalwrt `owrt` 分支**（`87ef5b49`）：`MTK-AUTO` 工作流对应配置（H5000M / AP3000M）由原源码切换至 [VIKINGYFY/immortalwrt](https://github.com/VIKINGYFY/immortalwrt) 的 `owrt` 分支；`X86` 配置保持 [immortalwrt/immortalwrt](https://github.com/immortalwrt/immortalwrt) 主线 `master` 分支不变。

### 文档同步

- `README.md` — 支持配置表新增「编译源码」列并补 X86 行；快速开始、固件底包、源码上游鸣谢补充双源码分支说明；在线升级标签示例更新为 `H5000M-qmodem-next-VIKINGYFY-owrt-...` / `X86-qmodem-next-immortalwrt-master-...`；文档更新日期改为 2026-08-29
- `index.html` — 「技术规格」卡片改为「双源码构建」，注明 H5000M / AP3000M 基于 VIKINGYFY owrt 分支、x86 基于主线 master
- `CHANGELOG.md` — 重构当日条目，按提交分条记录本轮编译耗时优化

### 变更文件

- `.github/workflows/WRT-CORE.yml` — 缓存键与 `restore-keys` 改造、新增 `dl` 缓存、启用 ccache、`timeout-minutes`、缓存 `save-always`、并行重试、新增 AirPi Rust 预编译步骤、注入调用移入受保护子 shell
- `.github/workflows/Cache-Clean.yml` — 取消每周定时全量清缓存（改为手动触发），避免每周一次强制冷启动
- `Scripts/Packages.sh` — AirPi 插件按机型条件引入
- `Scripts/inject_airpi_prebuilt.py` — 新增，向 `luci-app-airpi-fancontrol` 的 Makefile 注入 `AIRPI_PREBUILT` 标记
- `Config/AP3000M-qmodem.txt`、`Config/AP3000M-qmodem-next.txt` — 移除无人使用的 `luci-compat` / `luci-lua-runtime`（插件 v4.0 起为纯 JS 实现，仅依赖 `luci-base`）

## [2026-08-25]

### 新增

- **TTYD Web 终端**：全机型默认集成 [ttyd](https://github.com/tsl0922/ttyd) 网页命令行终端，LuCI「系统 → TTYD 终端」页面可在浏览器直接操作设备 Shell。`Config/GENERAL.txt` 新增并默认启用 `ttyd`、`luci-app-ttyd`、`luci-i18n-ttyd-zh-cn` 三个软件包。

### 变更文件

- `Config/GENERAL.txt` — 新增 TTYD Web 终端配置段（`ttyd` / `luci-app-ttyd` / `luci-i18n-ttyd-zh-cn`，均默认启用）

## [2026-08-18]

### 修复
- **ovpn-dco 编译失败（过时补丁与上游冲突）**：最新 Actions 运行（`MTK-AUTO` / `OWRT-ALL`）全部在 `Compile Firmware` 阶段因 `ovpn-dco` 包构建失败。`Scripts/Handles.sh` 此前会向 feeds 的 `ovpn-dco` 包注入自研补丁 `0002-fix-recvmsg-addr-len-6.18.40.patch`（修复 Linux 6.18.40+ recvmsg 兼容性），但上游 `ovpn-backports` 在 7.1.0.2026080300 版本已内置完全相同的修复（`linux-compat.h` 的 `OVPN_PROTO_RECVMSG_HAS_ADDR_LEN` 宏 + `tcp.c` 的 `#elif OVPN_PROTO_RECVMSG_HAS_ADDR_LEN`），继续注入旧补丁导致 `patch` hunk 失败（`1 out of 1 hunk FAILED`），`ERROR: package/feeds/packages/ovpn-dco failed to build`。已移除该过时补丁注入块，由上游自带修复接管。

### 变更文件
- `Scripts/Handles.sh` — 移除 ovpn-dco 0002 过时补丁注入块

## [2026-08-15]

### 修复
- **CI 编译失败修复（apt 源哈希不一致 + dockerd feeds 回归）**：最新 Actions 运行（`MTK-AUTO` / `OWRT-ALL`）中 `H5000M-qmodem-next` 与 `X86-qmodem*` 编译失败。
  - **H5000M-qmodem-next**：`WRT-CORE.yml` 的 `Initialization Environment` 执行 `apt update` 时，GitHub runner 预置的 `google-chrome` apt 源镜像偶发哈希不一致（`File has unexpected size (1411 != 1412)`），`apt update` 退出 100 中断整个初始化步骤。已在 `apt update` 前移除 `google-chrome*.list` 并增加一次重试，使非必需源的临时故障不再阻断构建。
  - **X86-qmodem / X86-qmodem-next**：`Config/X86-qmodem*.txt` 中 `CONFIG_PACKAGE_luci-app-dockerman=y` 拉入 `feeds/packages` 的 `dockerd`（29.6.1），该包在 immortalwrt/packages master 于 2026-08-14 引入回归——`hack/make.sh binary` 在复制嵌套可执行文件时路径为空导致 `cp: cannot stat ''`，进而 `make[3]: *** [Makefile:166 ...] Error 1` 使 `world` 编译失败（08-13 同配置仍成功，属 feeds 漂移）。已将 `luci-app-dockerman` 置为 `=n` 移除损坏依赖；该改动不影响 qmodem 主体功能，feeds/packages 修复 dockerd 后改回 `=y` 即可恢复 Docker 支持。

### 变更文件
- `.github/workflows/WRT-CORE.yml` — `apt update` 容错：移除 google-chrome 源 + 重试一次
- `Config/X86-qmodem-next.txt`、`Config/X86-qmodem.txt` — `luci-app-dockerman` 由 `=y` 改为 `=n`

## [2026-08-12]

### 修复

- **HomeProxy ucode 兼容性修复**：ImmortalWrt master 已移除 `luci.sys.init_action` 且 ucode 不含 `math` 模块，导致订阅更新与客户端配置生成失败（sing-box 无法启动，页面报 "URLTest: 无效节点"）。在 `Scripts/Handles.sh` 中加入自动覆盖修复，CI 构建时替换上游的两个脚本：
  - `update_subscriptions.uc`：移除 `import { init_action } from 'luci.sys'`，将 `init_action('homeproxy', 'restart')` 替换为 `system('/etc/init.d/homeproxy restart >/dev/null 2>&1')`。
  - `generate_client.uc`：移除 `import { isnan } from 'math'`，将 `isnan(int(i))` 替换为 `type(int(i)) === 'double'`。
  - 修复脚本存放于 `Scripts/homeproxy/`，不包含节点信息。

## [2026-08-10]

### 新增
- **在线升级插件 `luci-app-online-upgrade`**：所有机型默认启用，支持从本仓库 GitHub Releases 在线升级固件。
- **按机型自动匹配固件**：构建时将设备身份（机型 + QModem 前端类型 + 构建标签）烙入 `/etc/online-upgrade-device`，插件据此动态解析本机对应配置的最新 Release 并匹配正确的固件包，避免下错型号/前端。

### 变更文件
- `Scripts/Packages.sh` — 新增 `gooyjq/luci-app-online-upgrade` 仓库克隆
- `Config/GENERAL.txt` — 新增 `CONFIG_PACKAGE_luci-app-online-upgrade=y`（全机型启用）
- `Scripts/online-upgrade/online-upgrade.sh` — 定制脚本：设备身份读取 + 自动匹配 Release + 构建标签判新
- `Scripts/online-upgrade/99-online-upgrade` — 定制默认 UCI 配置（仓库、代理、自动匹配）
- `Scripts/Handles.sh` — 烙入设备身份文件 + 覆盖上游插件脚本/默认值
- `README.md` — 补充在线升级说明

### 修复
- **在线升级 Release 识别**：`online-upgrade.sh` 中 `grep "tag_name":"` 缺少空格，与 GitHub API 实际返回的 `"tag_name": "` 不匹配，导致自动匹配模式无法找到标签。已修正正则并替换有 bug 的 `jsonfilter`（处理大 JSON 卡死）为 `grep`/`sed` 方案。
- **固件文件匹配通配**：`FIRMWARE_PATTERN` 默认值 `squashfs-sysupgrade\.bin$` 太严格，无法匹配文件名中间含分支/日期等额外字段的实际固件（如 `squashfs-sysupgrade-immortalwrt-master-wifi-yes-26.08.10.bin`）。已改为 `squashfs-sysupgrade.*\.bin$`，同时覆盖 `Handles.sh` 构建时设备身份文件和 `99-online-upgrade` 默认 UCI。
- **前端页面显示实际配置**：LuCI 在线升级页面此前硬编码了默认仓库地址而非从 UCI 读取，导致页面始终显示 `gooyjq/ImmortalWrt-Builder` 等默认值。现新增 `fix-frontend.py` 构建脚本，自动修复前端 JS：页面加载时从 UCI 读取 `repo`/`tag`/`firmware_pattern`/`proxy` 并填充表单，`saveCfg` 同时保存全部四项配置。

### 变更文件
- `Scripts/online-upgrade/online-upgrade.sh` — 修复 tag 匹配 + jsonfilter→grep + ASSET_BLOCK 范围
- `Scripts/online-upgrade/99-online-upgrade` — FIRMWARE_PATTERN 通配
- `Scripts/online-upgrade/fix-frontend.py` — 新增：构建时修复前端 JS 从 UCI 读配置
- `Scripts/Handles.sh` — FIRMWARE_PATTERN 通配 + 调用 fix-frontend.py

## [2026-08-09]

### 修复
- **WiFi 加密**：修复 AP3000M 开源 mt76 驱动下 WiFi 密码不生效的问题。`mac80211.uc` 默认生成 `encryption='none'`，Settings.sh 仅修改了 `ssid` 和 `key` 而未设置加密方式，导致密码被忽略。现已追加 `encryption='psk2'` 设置。
- **默认时区**：修复固件默认时区为 UTC 的问题。`config_generate` 默认写入 `timezone='GMT0'` / `zonename='UTC'`，现已改为 `CST-8` / `Asia/Shanghai`（北京时间）。
- **AP3000M 风扇插件缺失**：修复 AP3000M 编译时 `luci-app-airpi-fancontrol` 和 `kmod-airpi-gpio-fan` 未被编入的问题。`Packages.sh` 中仅有 H5000M 风扇插件，现已追加 AP3000M 对应的 `luci-app-airpi3000m-fancontrol` 仓库克隆语句。

### 变更文件
- `Scripts/Settings.sh` — WiFi 加密修复 + 默认时区修复
- `Scripts/Packages.sh` — 新增 `luci-app-airpi-fancontrol` 仓库克隆
