#!/bin/bash
# SPDX-License-Identifier: MIT
# Copyright (C) 2026 VIKINGYFY

fail() {
	echo "::error::$*"
	exit 1
}

warn() {
	echo "::warning::$*"
}

# 源码替换必须校验「是否真的命中」：sed -i 匹配 0 处仍返回 0，
# 静默失配会变成「编译全绿、固件里却是上游默认值」。
sed_verify() {
	local file="$1" expr="$2" desc="$3" before after
	before="$(cksum < "$file")"
	sed -i "$expr" "$file"
	after="$(cksum < "$file")"
	if [ "$before" = "$after" ]; then
		warn "无线源码注入未命中（$desc）：$expr —— 已由 uci-defaults 兜底"
		return 1
	fi
	echo "wifi sed hit: $desc"
	return 0
}

#移除luci-app-attendedsysupgrade
sed -i "/attendedsysupgrade/d" $(find ./feeds/luci/collections/ -type f -name "Makefile")
#修改默认主题
sed -i "s/luci-theme-bootstrap/luci-theme-$WRT_THEME/g" $(find ./feeds/luci/collections/ -type f -name "Makefile")
#修改immortalwrt.lan关联IP
sed -i "s/192\.168\.[0-9]*\.[0-9]*/$WRT_IP/g" $(find ./feeds/luci/modules/luci-mod-system/ -type f -name "flash.js")
#添加编译日期标识
sed -i "s/(\(luciversion || ''\))/(\1) + (' \/ $WRT_MARK-$WRT_DATE')/g" $(find ./feeds/luci/modules/luci-mod-status/ -type f -name "10_system.js")

WIFI_SH=$(find ./target/linux/mediatek/filogic/base-files/etc/uci-defaults/ -type f -name "*set-wireless.sh" 2>/dev/null)
WIFI_UC="./package/network/config/wifi-scripts/files/lib/wifi/mac80211.uc"
MTWIFI_SH="./package/mtk/applications/mtwifi-cfg/files/mtwifi.sh"

# 设备 WiFi 世代选择：AP3000M 为 WiFi6（802.11ax），H5000M 为 WiFi7（802.11be）。
# 无线默认值按世代区分（Config/OWRT-DEFAULT.txt 中 *_WIFI7 后缀为 WiFi7 专属默认，
# 无后缀为 WiFi6 默认，保持历史兼容）；WRT_CONFIG 由工作流按配置名传入，
# 未知设备一律按 WiFi6 处理。
if [[ "${WRT_CONFIG:-}" == *H5000M* ]]; then
	WRT_SSID="${WRT_SSID_WIFI7:-$WRT_SSID}"
	WRT_WORD="${WRT_WORD_WIFI7:-$WRT_WORD}"
	WIFI_ENCRYPTION="${WIFI_ENCRYPTION_WIFI7:-$WIFI_ENCRYPTION}"
	WIFI_COUNTRY="${WIFI_COUNTRY_WIFI7:-$WIFI_COUNTRY}"
	WIFI_2G_WIDTH="${WIFI_2G_WIDTH_WIFI7:-$WIFI_2G_WIDTH}"
	WIFI_5G_WIDTH="${WIFI_5G_WIDTH_WIFI7:-$WIFI_5G_WIDTH}"
fi

# ===== 兜底归一（必须早于任何 sed / 模板生成）=====
# Config/OWRT-DEFAULT.txt 由工作流 Load Default Settings 步骤写入 $GITHUB_ENV，
# 本脚本自身不解析该文件。本地单独执行或该步骤缺失时这些变量为空；若不归一，
# 下面的 sed 会写出 `width = ;` 这类空值，反而比不注入更糟。
WRT_SSID="${WRT_SSID:-OWRT}"
WRT_WORD="${WRT_WORD:-12345678}"
WIFI_ENCRYPTION="${WIFI_ENCRYPTION:-psk-mixed}"
WIFI_COUNTRY="${WIFI_COUNTRY:-CN}"
WIFI_2G_WIDTH="${WIFI_2G_WIDTH:-40}"
WIFI_5G_WIDTH="${WIFI_5G_WIDTH:-160}"

# 加密策略默认 psk-mixed（WPA/WPA2 混合，兼容新老终端）；
# MTK 闭源驱动栈（mtwifi）的 UCI 加密值需追加 +ccmp 后缀
WIFI_ENCRYPTION_UCI="${WIFI_ENCRYPTION:-psk-mixed}"
[ -f "$MTWIFI_SH" ] && WIFI_ENCRYPTION_UCI="${WIFI_ENCRYPTION_UCI}+ccmp"

# 上游 mac80211.uc 有两代实现，源码级 sed 只在旧版上有效：
#   旧版（immortalwrt/immortalwrt@master）：print(`set ${si}.ssid='...'`) 模板，
#        `ssid='` / `key='` / `encryption='` / `country='` 可被 sed 命中；
#   新版（VIKINGYFY/immortalwrt@owrt）：set_section(name,'wifi-iface',{ssid:...})
#        对象字面量，上述模式全部匹配不到（实测 NO-OP）。
# 因此先在编译期判定属于哪一代，再决定是否做源码级注入，并对每次替换校验命中。
WIFI_UC_LEGACY=0
[ -f "$WIFI_UC" ] && grep -q "ssid='" "$WIFI_UC" && WIFI_UC_LEGACY=1

if [ -f "$MTWIFI_SH" ]; then
	# 修改 MTK 闭源 Wi-Fi 驱动栈的默认名称和密码
	sed_verify "$MTWIFI_SH" "s/ImmortalWrt-[[:alnum:].-]*/$WRT_SSID/g" "MTK 驱动栈 SSID"
	sed_verify "$MTWIFI_SH" "s/encryption=none/encryption=$WIFI_ENCRYPTION_UCI/g" "MTK 驱动栈加密方式"
	# 先移除可能存在的默认 key 行，再在 encryption 行后追加配置密钥（保证唯一且生效）
	sed -i "/set wireless.default_\${dev}.key=/d" "$MTWIFI_SH"
	sed -i "/set wireless.default_\${dev}.encryption=/a\\					set wireless.default_\${dev}.key='$WRT_WORD'" "$MTWIFI_SH"
elif [ -n "${WIFI_SH:-}" ] && [ -f "$WIFI_SH" ]; then
	#修改WIFI名称
	sed_verify "$WIFI_SH" "s/BASE_SSID='.*'/BASE_SSID='$WRT_SSID'/g" "SSID"
	#修改WIFI密码
	sed_verify "$WIFI_SH" "s/BASE_WORD='.*'/BASE_WORD='$WRT_WORD'/g" "密码"
elif [ -f "$WIFI_UC" ]; then
	# 频宽：两代上游都保留 `width = 20;` / `width > 80` / `width = 80;`
	# 这三处字面量，逐条校验命中即可。
	# 目标值与上游默认值相同时不做替换：替换结果与原串一致，cksum 不变，
	# 会被误判成「未命中」——这类情况本来就已经是目标状态。
	if [ "$WIFI_2G_WIDTH" = "20" ]; then
		echo "wifi sed skip: 2.4G 频宽已经是上游默认 20"
	else
		sed_verify "$WIFI_UC" "s/width = 20;/width = $WIFI_2G_WIDTH;/g" "2.4G 频宽"
	fi
	if [ "$WIFI_5G_WIDTH" = "80" ]; then
		echo "wifi sed skip: 5G 频宽已经是上游默认 80"
	else
		sed_verify "$WIFI_UC" "s/width > 80)/width > $WIFI_5G_WIDTH)/g" "5G 频宽上限"
		sed_verify "$WIFI_UC" "s/width = 80;/width = $WIFI_5G_WIDTH;/g" "5G 频宽"
	fi
	if [ "$WIFI_UC_LEGACY" -eq 1 ]; then
		sed_verify "$WIFI_UC" "s/ssid='.*'/ssid='$WRT_SSID'/g" "SSID"
		sed_verify "$WIFI_UC" "s/encryption='none'/encryption='$WIFI_ENCRYPTION_UCI'/g" "加密方式"
		sed_verify "$WIFI_UC" "s/key='.*'/key='$WRT_WORD'/g" "密码"
		sed_verify "$WIFI_UC" "s/country='.*'/country='${WIFI_COUNTRY:-CN}'/g" "国家码"
	else
		warn "上游 mac80211.uc 已改用对象字面量（无 ssid=' 模式），跳过源码级 SSID / 密码 / 加密 / 国家码注入；这些字段由 /etc/config/router-tool 与 uci-defaults 负责"
	fi
fi

# ===== 出厂无线默认参数（国家 / 频宽 / 加密）=====
# 由 Config/OWRT-DEFAULT.txt 驱动，生成首次启动脚本强制覆盖各驱动栈默认值，
# 保证 2.4G / 5G 频宽、国家码与加密策略出参一致。
# htmode 前缀按世代区分：WiFi6（802.11ax）2.4G / 5G 均用 HE；
# WiFi7（802.11be）2.4G / 5G 均用 EHT；同机两个频段世代一致。
if [[ "${WRT_CONFIG:-}" == *H5000M* ]]; then
	WIFI_2G_HTMODE="EHT${WIFI_2G_WIDTH:-40}"
	WIFI_5G_HTMODE="EHT${WIFI_5G_WIDTH:-160}"
else
	WIFI_2G_HTMODE="HE${WIFI_2G_WIDTH:-40}"
	WIFI_5G_HTMODE="HE${WIFI_5G_WIDTH:-160}"
fi

# ===== 参数校验：非法值在编译期红掉，而不是产出一台连不上 Wi-Fi 的路由器 =====
# 口径与上游 mac80211.uc 的 preset 校验一致：SSID ≤ 32 字节且无控制字符，
# key 为 8–63 位可打印 ASCII。加密方式此处只校验「裸策略名」，
# +ccmp 后缀由上面的 WIFI_ENCRYPTION_UCI 追加。
validate_wireless() {
	local ssid="$1" key="$2" enc="$3" ctry="$4" w m ssid_bytes key_len
	[ -n "$ssid" ] || fail "Wi-Fi 名称为空：请检查 Config/OWRT-DEFAULT.txt 的 WRT_SSID 或工作流输入 WRT_SSID"

	ssid_bytes="$(printf '%s' "$ssid" | wc -c | tr -d '[:space:]')"
	[ "$ssid_bytes" -le 32 ] ||
		fail "Wi-Fi 名称超过 32 字节（当前 ${ssid_bytes} 字节）：$ssid"
	printf '%s' "$ssid" | LC_ALL=C grep -q '[[:cntrl:]]' &&
		fail "Wi-Fi 名称含控制字符（换行 / 制表符等）：$ssid"

	# uci 配置与生成的 shell 片段都以单引号包裹取值，这两个字符无法安全转义
	case "$ssid" in *\'* | *\\*) fail "Wi-Fi 名称含不支持的字符（' 或 \\）：$ssid" ;; esac
	case "$key" in *\'* | *\\*) fail "Wi-Fi 密码含不支持的字符（' 或 \\）" ;; esac

	if [ "$enc" != "none" ]; then
		key_len="${#key}"
		[ "$key_len" -ge 8 ] && [ "$key_len" -le 63 ] ||
			fail "Wi-Fi 密码长度必须在 8–63 位之间（当前 ${key_len} 位）；仅加密方式为 none 时允许留空"
		printf '%s' "$key" | LC_ALL=C grep -qE '^[ -~]+$' ||
			fail "Wi-Fi 密码含非可打印 ASCII 字符（仅支持 0x20–0x7E）"
	fi

	printf '%s' "$ctry" | grep -qE '^[A-Z]{2}$' ||
		fail "国家 / 地区码必须是 2 位大写字母（当前：$ctry），例如 CN / US / JP"

	case "$enc" in
		none | psk | psk2 | psk-mixed | sae | sae-mixed | \
		psk+ccmp | psk2+ccmp | psk-mixed+ccmp | sae+ccmp | sae-mixed+ccmp | \
		psk+tkip | psk2+tkip | psk-mixed+tkip) ;;
		*) fail "不支持的加密方式：$enc（可选 none / psk / psk2 / psk-mixed / sae / sae-mixed 及其 +ccmp / +tkip 变体）" ;;
	esac

	for w in "$WIFI_2G_WIDTH" "$WIFI_5G_WIDTH"; do
		case "$w" in
			20 | 40 | 80 | 160 | 320) ;;
			*) fail "不支持的频宽：$w（可选 20 / 40 / 80 / 160 / 320，单位 MHz）" ;;
		esac
	done
}

validate_wireless "${WRT_SSID:-OWRT}" "${WRT_WORD:-12345678}" "${WIFI_ENCRYPTION:-psk-mixed}" "${WIFI_COUNTRY:-CN}"

# ===== 上游原生 build-time preset（若上游提供）=====
# 上游读取 preset = cfg.get_all('/etc/config/router-tool')?.defaults，
# 要求 section 名 defaults、类型 wireless，且同时给出 ssid 与 key，
# 否则整份 preset 被判为 null。该接口不覆盖 country / encryption，
# 且 SSID 会被追加 "-2.4G" / "-5.2G" 后缀 —— 真正的一致性由下面的
# uci-defaults 保证，这里只是把上游默认值也拉齐。
WIFI_UC_FOR_PRESET="./package/network/config/wifi-scripts/files/lib/wifi/mac80211.uc"
if [ -f "$WIFI_UC_FOR_PRESET" ] && grep -q "router-tool" "$WIFI_UC_FOR_PRESET"; then
	if [ "${WIFI_ENCRYPTION:-psk-mixed}" = "none" ]; then
		warn "加密方式为 none：上游 preset 要求必须提供 key，已跳过 router-tool（由 uci-defaults 处理）"
	else
		mkdir -p ./files/etc/config
		{
			echo "# 由 Scripts/Settings.sh 构建期生成，勿手改"
			echo "# 上游 mac80211.uc 通过 cfg.get_all('/etc/config/router-tool').defaults 读取"
			echo "config wireless 'defaults'"
			printf "\toption ssid '%s'\n" "${WRT_SSID:-OWRT}"
			printf "\toption key '%s'\n" "${WRT_WORD:-12345678}"
		} > ./files/etc/config/router-tool
		echo "router-tool preset written: ssid=${WRT_SSID:-OWRT}"
	fi
fi

# ===== 权威注入：首启 uci-defaults =====
# 命名为 99zz- 而不是原来的 10-：AP3000M 的 99-ap3000m-eeprom 会把 radio1
# 钉成 band=5g / channel=36 / htmode=HE160，10- 排在它前面会被反向覆盖，
# 导致 Config/OWRT-DEFAULT.txt 里配的 5G 频宽在 AP3000M 上失效。
# 另外原来固定遍历 radio0/radio1、default_radio0/default_radio1：
#   - 机型的 section 名不是这四种时（radio2 / default_radio2）注入会漏；
#   - X86 上 /etc/config/wireless 存在但没有 radio 时，uci set 会凭空造出
#     幽灵 wifi-device section。
# 改为按实际存在的 section 遍历，两类问题一并解决。
WIFI_DEFAULTS_DIR="./files/etc/uci-defaults"
mkdir -p "$WIFI_DEFAULTS_DIR"
WIFI_SEED="$WIFI_DEFAULTS_DIR/99zz-wifi-defaults"
cat > "$WIFI_SEED" <<EOF
#!/bin/sh
# SPDX-License-Identifier: MIT
# 出厂默认无线参数：构建时由 Scripts/Settings.sh 依据 Config/OWRT-DEFAULT.txt 生成
WIFI_SSID='${WRT_SSID:-OWRT}'
WIFI_KEY='${WRT_WORD:-12345678}'
WIFI_ENCRYPTION='$WIFI_ENCRYPTION_UCI'
WIFI_2G_WIDTH='$WIFI_2G_HTMODE'
WIFI_5G_WIDTH='$WIFI_5G_HTMODE'
WIFI_COUNTRY='${WIFI_COUNTRY:-CN}'
SIGNATURE="\$WIFI_SSID|\$WIFI_KEY|\$WIFI_ENCRYPTION|\$WIFI_2G_WIDTH|\$WIFI_5G_WIDTH|\$WIFI_COUNTRY"
MARKER='/etc/wireless-factory-defaults'

# 不再检查 /etc/config/wireless 是否存在：uci show 本身就能判定，
# 多一条硬路径判断只会多一个静默退出的分支（uci-defaults 之间按文件名字典序
# 执行，配置是否已生成取决于目标板的 wifi-detect 脚本，不该在这里赌）。
command -v uci >/dev/null 2>&1 || exit 0
uci -q show wireless >/dev/null 2>&1 || exit 0

# 幂等：默认值未变则不覆盖，保留用户在 LuCI 里的修改；
# 改了 Config/OWRT-DEFAULT.txt（签名变化）才重新种子。
if [ -f "\$MARKER" ] && [ "\$(cat "\$MARKER" 2>/dev/null)" = "\$SIGNATURE" ]; then
	exit 0
fi

# radio 级：国家码 + 频宽（只改真实存在的 wifi-device，避免造出幽灵 section）。
# 6GHz 跳过：地区管制与 320MHz 需单独规划，强行覆盖可能让 6G 射频起不来。
for radio in \$(uci -q show wireless 2>/dev/null | sed -n 's/^wireless\.\([^.=]*\)=wifi-device\$/\1/p'); do
	case "\$(uci -q get wireless.\$radio.band 2>/dev/null)" in
		2g) uci -q set wireless.\$radio.htmode="\$WIFI_2G_WIDTH" ;;
		5g) uci -q set wireless.\$radio.htmode="\$WIFI_5G_WIDTH" ;;
		*) continue ;;
	esac
	uci -q set wireless.\$radio.country="\$WIFI_COUNTRY"
done

# iface 级：SSID / 加密 / 密码（仅 AP 模式，STA / mesh 不动）
for def in \$(uci -q show wireless 2>/dev/null | sed -n 's/^wireless\.\([^.=]*\)=wifi-iface\$/\1/p'); do
	[ "\$(uci -q get wireless.\$def.mode 2>/dev/null)" = "ap" ] || continue
	uci -q set wireless.\$def.ssid="\$WIFI_SSID"
	uci -q set wireless.\$def.encryption="\$WIFI_ENCRYPTION"
	if [ "\$WIFI_ENCRYPTION" = "none" ]; then
		uci -q delete wireless.\$def.key
	else
		uci -q set wireless.\$def.key="\$WIFI_KEY"
	fi
	uci -q set wireless.\$def.disabled=0
done

uci -q commit wireless 2>/dev/null
printf '%s' "\$SIGNATURE" > "\$MARKER"
exit 0
EOF
chmod +x "$WIFI_SEED"
echo "wifi defaults injected: 2G=${WIFI_2G_HTMODE} 5G=${WIFI_5G_HTMODE} country=${WIFI_COUNTRY:-CN} encryption=${WIFI_ENCRYPTION_UCI}"

# ===== 在线升级插件：按机型生成出厂预设 =====
# 必须在 make defconfig 之前执行：此刻 .config 已含 Config/GENERAL.txt 的
# CONFIG_PACKAGE_luci-app-online-upgrade=y，脚本据此决定是否生成
# ./files/etc/config/online-upgrade（覆盖包自带的 conffile）。
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
bash "$SCRIPT_DIR/OnlineUpgradePreset.sh" || exit 1

CFG_FILE="./package/base-files/files/bin/config_generate"
#修改默认IP地址
sed -i "s/192\.168\.[0-9]*\.[0-9]*/$WRT_IP/g" $CFG_FILE
#修改默认主机名
sed -i "s/hostname='.*'/hostname='$WRT_NAME'/g" $CFG_FILE

# ===== 默认时区（北京时间）与 NTP 服务器 =====
# 统一由 Scripts/patch-system-defaults.py 改写 generate_static_system()：
#   - timezone='CST-8' / zonename='Asia/Shanghai'（不再依赖上游分支的默认值，
#     immortalwrt@master 默认 GMT0/UTC，owrt 默认 CST-8/Asia/Shanghai）；
#   - NTP 只保留 WRT_NTP_SERVERS 列表（默认 ntp.tencent.com / time.cloudflare.com /
#     ntp.aliyun.com），上游其它 NTP 服务器全部删除；
#   - 屏蔽 board.json 的 timezone / ntpserver 二次覆盖。
# 脚本自带语法检查与自检，定位不到上游结构或结果不符即令构建失败。
WRT_TIMEZONE="${WRT_TIMEZONE:-CST-8}" \
	WRT_ZONENAME="${WRT_ZONENAME:-Asia/Shanghai}" \
	WRT_NTP_SERVERS="${WRT_NTP_SERVERS:-ntp.tencent.com time.cloudflare.com ntp.aliyun.com}" \
	python3 "$SCRIPT_DIR/patch-system-defaults.py" --file "$CFG_FILE" || exit 1

#配置文件修改
echo "CONFIG_PACKAGE_luci=y" >> ./.config
echo "CONFIG_LUCI_LANG_zh_Hans=y" >> ./.config
echo "CONFIG_PACKAGE_luci-theme-$WRT_THEME=y" >> ./.config

# ===== 主题配套包 =====
# 默认主题由 WRT_THEME 决定（当前 vantage）；luci-theme-bootstrap 已在脚本开头被
# 替换成 luci-theme-$WRT_THEME，故未安装的主题不会抢占默认样式。
# 各主题的配套包名并不统一（aurora → luci-app-aurora-config、vantage →
# luci-app-vantage 仪表盘、argon → luci-app-argon-config），无脑拼
# luci-app-$WRT_THEME-config 会写出不存在的符号；这类符号在 defconfig 阶段被
# 静默丢弃，直接触发 check_defconfig.py 的「请求 y 却未生效」硬断言（构建失败）。
THEME_PKG=""
case "$WRT_THEME" in
	aurora)  THEME_PKG="luci-app-aurora-config" ;;
	vantage) THEME_PKG="luci-app-vantage" ;;
	argon)   THEME_PKG="luci-app-argon-config" ;;
esac
if [ -n "$THEME_PKG" ]; then
	echo "CONFIG_PACKAGE_$THEME_PKG=y" >> ./.config
fi

# Aurora 保留为可选主题（编入固件但不再默认），可在「系统 → 语言和界面」切回
if [ "$WRT_THEME" != "aurora" ]; then
	echo "CONFIG_PACKAGE_luci-theme-aurora=y" >> ./.config
	echo "CONFIG_PACKAGE_luci-app-aurora-config=y" >> ./.config
fi

# ===== 默认主题种子（首启动 uci-defaults）=====
# 集合依赖换成 luci-theme-$WRT_THEME 只能保证「该主题被安装」，无法保证
# /etc/config/luci 的 mediaurlbase 指向它：该文件是 conffile，sysupgrade 保留旧
# 配置时仍写着上一代默认（/luci-static/aurora），而主题包自带的 30_luci-theme-*
# 脚本只在 luci.themes.<Name> 首次注册时才写 mediaurlbase，升级路径不会切换。
# 这里生成一个排在 30_* 之后执行的种子脚本：
#   - 主题目录不存在（未编入）则不动配置，避免留下坏路径；
#   - 用 luci.main.theme_seeded 记录已种子过的默认主题，同一代主题只种一次，
#     用户此后在 LuCI 里改的主题不会被每次升级重置；日后更换默认主题时该值
#     不等，种子脚本会重新生效。
THEME_SEED_DIR="./files/etc/uci-defaults"
mkdir -p "$THEME_SEED_DIR"
THEME_NAME="$(printf '%s' "${WRT_THEME:0:1}" | tr '[:lower:]' '[:upper:]')${WRT_THEME:1}"
cat > "$THEME_SEED_DIR/40-luci-default-theme" <<EOF
#!/bin/sh
# 出厂默认主题：构建时由 Scripts/Settings.sh 依据 WRT_THEME 生成，勿手改
THEME='$WRT_THEME'
THEME_NAME='$THEME_NAME'

[ -n "\$THEME" ] || exit 0
[ -d "/www/luci-static/\$THEME" ] || exit 0
[ "\$(uci -q get luci.main.theme_seeded)" = "\$THEME" ] && exit 0

uci -q set "luci.themes.\$THEME_NAME=/luci-static/\$THEME"
uci -q set luci.main.mediaurlbase="/luci-static/\$THEME"
uci -q set luci.main.theme_seeded="\$THEME"
uci -q commit luci
exit 0
EOF
chmod +x "$THEME_SEED_DIR/40-luci-default-theme"
echo "default theme seeded: $WRT_THEME"

# ===== kmod-nft-fullcone 按源码实际能力裁剪 =====
# 该内核模块由 immortalwrt 系源码提供（package/network/utils/fullconenat-nft，
# 且 firewall4 自身 DEPENDS:=+kmod-nft-fullcone，两个分支都会自动编入）；
# 但 VIKINGYFY/immortalwrt 改用 fullconenat-sonic 内核补丁实现 fullcone
# （firewall4 默认 option fullcone 1），树里根本没有这个包。
# 请求树中不存在的符号会被 defconfig 静默丢弃，Verify Config 直接判失败
# （run #133 的 H5000M-modem-pro 即此因）。这里以源码树中的包定义为准：
# 找不到 KernelPackage/nft-fullcone 就删掉请求，避免误报。
if ! grep -rqs --include=Makefile "KernelPackage/nft-fullcone" ./package/; then
	sed -i "/^CONFIG_PACKAGE_kmod-nft-fullcone=/d" ./.config
	echo "kmod-nft-fullcone: 当前源码未提供该包（fullcone 由源码内置方案实现），已从请求配置移除"
fi

#引入私有扩展配置
if [ -f "$GITHUB_WORKSPACE/Config/PRIVATE.txt" ]; then
	echo "Applying private configurations from PRIVATE.txt..."
	cat $GITHUB_WORKSPACE/Config/PRIVATE.txt >> ./.config
fi

#手动调整的插件
if [ -n "$WRT_PACKAGE" ]; then
	echo -e "$WRT_PACKAGE" >> ./.config
fi

# ===== LAN DHCP 默认加固与 dnsmasq 后台探测残留清理 =====
REPO_SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
if [ ! -f "$REPO_SCRIPTS_DIR/patch-dhcp-defaults.sh" ]; then
	echo "::error::缺少 DHCP 默认加固脚本 patch-dhcp-defaults.sh"
	exit 1
fi
bash "$REPO_SCRIPTS_DIR/patch-dhcp-defaults.sh" || exit 1
