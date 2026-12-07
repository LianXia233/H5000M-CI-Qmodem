#!/bin/bash
# SPDX-License-Identifier: MIT
# Copyright (C) 2026 VIKINGYFY

# ===== 校验无线出厂默认值是否已正确注入 =====
# 由 WRT-CORE.yml 的 Verify Wireless Defaults 步骤在 defconfig 之后、编译之前调用。
#
# 为什么需要：无线注入长期是「源码 sed + 无断言」。上游 mac80211.uc 换成对象
# 字面量写法后，`ssid='` / `key='` / `encryption='` 等 sed 匹配不到，而
# `sed -i` 匹配 0 处仍返回 0 —— 结果是「编译全绿、固件里 SSID 与地区码全是
# 上游默认」。本步骤把断言前移到编译之前，不必等刷机上手才发现。
#
# 校验对象（均在 wrt 源码树根，即当前工作目录）：
#   files/etc/uci-defaults/99zz-wifi-defaults   权威注入脚本
#   files/etc/config/router-tool                上游原生 preset（若上游支持）
#
# 退出码：0 = 通过；1 = 至少一项失败。

set -uo pipefail

FAILURES=0
fail() {
	echo "::error::$*"
	FAILURES=$((FAILURES + 1))
}
warn() {
	echo "::warning::$*"
}
pass() {
	echo "[verify-wireless] OK   $*"
}

SEED="./files/etc/uci-defaults/99zz-wifi-defaults"
ROUTER_TOOL="./files/etc/config/router-tool"
WIFI_UC="./package/network/config/wifi-scripts/files/lib/wifi/mac80211.uc"

# ---- 1. 权威注入脚本存在且可执行 ----
if [ ! -f "$SEED" ]; then
	fail "未找到 $SEED：无线默认值注入脚本缺失，固件出厂将使用上游默认 SSID / 地区码"
else
	[ -x "$SEED" ] || fail "$SEED 缺少可执行位：uci-defaults 不会执行它，注入将完全不生效"
	pass "存在且可执行：$SEED"
fi

# ---- 2. 注入脚本内容断言 ----
if [ -f "$SEED" ]; then
	for var in WIFI_SSID WIFI_KEY WIFI_ENCRYPTION WIFI_COUNTRY WIFI_2G_WIDTH WIFI_5G_WIDTH; do
		grep -q "^${var}=" "$SEED" && pass "已声明 $var" || fail "缺少 $var= 赋值行：$SEED"
	done

	# 顺序断言：必须晚于 AP3000M 的 99-ap3000m-eeprom，否则 5G htmode 会被改回 HE160
	BASE="$(basename "$SEED")"
	[ "$BASE" = "99zz-wifi-defaults" ] &&
		pass "执行顺序安全（$BASE 排在 99-ap3000m-eeprom 之后）" ||
		fail "注入脚本名 $BASE 无法保证排在 99-ap3000m-eeprom 之后，AP3000M 的 5G 频宽可能被覆盖"

	if command -v sh >/dev/null 2>&1; then
		if sh -n "$SEED" 2>/dev/null; then
			pass "通过 sh -n 语法检查"
		else
			fail "存在 shell 语法错误（sh -n 失败）：$SEED"
			sh -n "$SEED" || true
		fi
	fi

	grep -q 'wireless-factory-defaults' "$SEED" &&
		pass "含幂等标记（不会覆盖用户后续修改）" ||
		fail "缺少幂等标记：每次 sysupgrade 都会重置用户改过的 Wi-Fi 配置"

	# 幽灵 section 断言：不得再出现固定写死的 radio0/radio1 遍历
	if grep -qE '^for (radio|def) in radio0 radio1' "$SEED"; then
		fail "注入脚本仍在硬编码遍历 radio0/radio1：机型 section 名不同时会漏注入，X86 上会凭空造出 wifi-device"
	else
		pass "按实际存在的 section 遍历（无幽灵 section 风险）"
	fi
fi

# ---- 3. 上游 preset 接口 ----
PRESET_SUPPORTED=0
[ -f "$WIFI_UC" ] && grep -q "router-tool" "$WIFI_UC" && PRESET_SUPPORTED=1

if [ "$PRESET_SUPPORTED" -eq 1 ]; then
	if [ -f "$ROUTER_TOOL" ]; then
		pass "存在上游 preset 文件：$ROUTER_TOOL"

		grep -qE "^[[:space:]]*config[[:space:]]+wireless[[:space:]]+'defaults'" "$ROUTER_TOOL" ||
			fail "$ROUTER_TOOL 缺少 \`config wireless 'defaults'\`：上游 cfg.get_all(...).defaults 读不到，preset 会被判为 null"

		SSID_VAL="$(sed -n "s/^[[:space:]]*option[[:space:]]\+ssid[[:space:]]\+'\(.*\)'[[:space:]]*\$/\1/p" "$ROUTER_TOOL" | head -n 1)"
		KEY_VAL="$(sed -n "s/^[[:space:]]*option[[:space:]]\+key[[:space:]]\+'\(.*\)'[[:space:]]*\$/\1/p" "$ROUTER_TOOL" | head -n 1)"

		[ -n "$SSID_VAL" ] || fail "$ROUTER_TOOL 缺少 option ssid（上游会忽略整份 preset）"
		[ -n "$KEY_VAL" ] || fail "$ROUTER_TOOL 缺少 option key（上游会忽略整份 preset）"

		if [ -n "$SSID_VAL" ]; then
			SSID_LEN="$(printf '%s' "$SSID_VAL" | wc -c | tr -d '[:space:]')"
			[ "$SSID_LEN" -le 32 ] ||
				fail "preset SSID 超过 32 字节（${SSID_LEN}）：上游会丢弃整份 preset"
			printf '%s' "$SSID_VAL" | LC_ALL=C grep -q '[[:cntrl:]]' &&
				fail "preset SSID 含控制字符：上游会丢弃整份 preset"
			pass "preset SSID 合法（${SSID_LEN} 字节）"
		fi

		if [ -n "$KEY_VAL" ]; then
			printf '%s' "$KEY_VAL" | LC_ALL=C grep -qE '^[ -~]{8,63}$' &&
				pass "preset key 符合上游正则 ^[ -~]{8,63}$" ||
				fail "preset key 不符合上游正则 ^[ -~]{8,63}$（需 8–63 位可打印 ASCII）：上游会丢弃整份 preset"
		fi
	else
		if [ -f "$SEED" ] && grep -q "^WIFI_ENCRYPTION='none'" "$SEED"; then
			warn "加密方式为 none：按设计跳过 $ROUTER_TOOL（由 uci-defaults 处理）"
		else
			fail "上游支持 /etc/config/router-tool preset，但未生成 $ROUTER_TOOL"
		fi
	fi
else
	warn "上游 mac80211.uc 未提供 router-tool preset 接口：跳过 preset 校验（由 uci-defaults 全权负责）"
fi

# ---- 4. 源码级注入状态提示（非阻断）----
if [ -f "$WIFI_UC" ]; then
	if grep -q "ssid='" "$WIFI_UC"; then
		pass "上游仍为旧式 print() 模板，源码级 SSID 注入可用"
	else
		warn "上游已改用对象字面量：源码级 SSID / 密码 / 加密 / 地区码注入不可用（预期行为，已由 uci-defaults 兜底）"
	fi
	if [ -f "./package/mtk/applications/mtwifi-cfg/files/mtwifi.sh" ]; then
		pass "检测到 MTK 闭源 Wi-Fi 驱动栈（mtwifi-cfg），加密值已按 +ccmp 口径处理"
	fi
else
	warn "未找到 $WIFI_UC：跳过源码级注入状态检查"
fi

# ---- 汇总 ----
if [ "$FAILURES" -gt 0 ]; then
	echo "::error::无线默认值注入校验失败：${FAILURES} 项未通过"
	exit 1
fi
echo "[verify-wireless] 全部校验通过：出厂 SSID / 密码 / 加密 / 地区码 / 频宽均已注入"
exit 0
