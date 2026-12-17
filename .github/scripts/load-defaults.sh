#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (C) 2026 VIKINGYFY
# 出厂默认值统一加载器（工作流与 Scripts/Settings.sh 共用）
#
# 用法：
#   工作流步骤：   bash .github/scripts/load-defaults.sh [默认值文件]
#   脚本内 source：source .github/scripts/load-defaults.sh [默认值文件]
#
# 规则（两个仓库完全一致）：
#   1. 文件只接受 KEY=VALUE；值可用单/双引号包裹，未加引号时「空白 + #」起行尾注释；
#      语法错误带行号终止，避免裸 source 静默截断后注入空值。
#   2. 键名必须在白名单内（防止配置文件注入任意变量），未知键告警并忽略。
#   3. 优先级：调用方显式环境变量（工作流入参）> 默认值文件 > 脚本内置兜底。
#   4. 可执行模式下把解析结果写入 $GITHUB_ENV，供后续所有步骤使用；
#      source 模式下写入当前 shell 变量。
set -uo pipefail

# 所有允许出现在 Config/OWRT-DEFAULT.txt 的配置键
DEFAULTS_WHITELIST="WRT_IP WRT_PW WRT_NAME WRT_THEME WRT_TIMEZONE WRT_ZONENAME WRT_NTP_SERVERS \
WRT_SSID WRT_WORD WIFI_ENCRYPTION WIFI_COUNTRY WIFI_2G_WIDTH WIFI_5G_WIDTH \
WRT_SSID_WIFI7 WRT_WORD_WIFI7 WIFI_ENCRYPTION_WIFI7 WIFI_COUNTRY_WIFI7 \
WIFI_2G_WIDTH_WIFI7 WIFI_5G_WIDTH_WIFI7 WIFI_2G_MODE WIFI_5G_MODE"

_defaults_fail() {
	echo "::error::$*" >&2
	# shell 中被 source 时不能 exit 杀掉调用方之外的东西？Settings.sh 期望失败即终止
	exit 1
}

# 解析单个默认值文件；结果以 KEY=VALUE 形式追加到 stdout。
# 仅在调用方环境变量为空时才采用文件值（环境变量优先）。
_parse_defaults_file() {
	local file="$1" line lineno=0 key value rest
	[ -f "$file" ] || _defaults_fail "默认值文件不存在：$file"

	while IFS= read -r line || [ -n "$line" ]; do
		lineno=$((lineno + 1))
		line="${line%$'\r'}"
		line="${line#"${line%%[![:space:]]*}"}"
		case "$line" in
			'' | '#'*) continue ;;
			[A-Za-z_]*=*) ;;
			*) _defaults_fail "$file:$lineno 语法错误（期望 KEY=VALUE）：$line" ;;
		esac
		key="${line%%=*}"
		case "$key" in
			*[!A-Za-z0-9_]*) _defaults_fail "$file:$lineno 非法键名：$key" ;;
		esac
		rest="${line#*=}"
		rest="${rest#"${rest%%[![:space:]]*}"}"
		case "$rest" in
			'"'*) value="${rest#\"}"; value="${value%%\"*}" ;;
			"'"*) value="${rest#\'}"; value="${value%%\'*}" ;;
			*)
				value="$(printf '%s' "$rest" | sed 's/[[:space:]][[:space:]]*#.*$//')"
				value="${value%"${value##*[![:space:]]}"}"
				;;
		esac
		case " $DEFAULTS_WHITELIST " in
			*" $key "*) ;;
			*)
				echo "::warning::$file:$lineno 忽略不在白名单内的键：$key" >&2
				continue
				;;
		esac
		# 已显式传入的非空环境变量优先
		if [ -n "${!key:-}" ]; then
			continue
		fi
		printf '%s=%s\n' "$key" "$value"
	done < "$file"
}

# 判断当前是被 source 还是直接执行
if (return 0 2>/dev/null); then
	_DEFAULTS_SOURCED=1
else
	_DEFAULTS_SOURCED=0
fi

DEFAULTS_FILE="${1:-${GITHUB_WORKSPACE:-.}/Config/OWRT-DEFAULT.txt}"
DEFAULTS_OUTPUT="$(_parse_defaults_file "$DEFAULTS_FILE")" || exit 1

if [ "$_DEFAULTS_SOURCED" -eq 1 ]; then
	while IFS='=' read -r _k _v; do
		[ -n "$_k" ] || continue
		printf -v "$_k" '%s' "$_v"
	done <<< "$DEFAULTS_OUTPUT"
	unset _k _v
else
	if [ -n "$DEFAULTS_OUTPUT" ]; then
		printf '%s\n' "$DEFAULTS_OUTPUT" >> "${GITHUB_ENV:?GITHUB_ENV 未设置（仅可在 GitHub Actions 中直接执行）}"
	fi
	echo "Loaded defaults from $DEFAULTS_FILE"
	if [ -n "$DEFAULTS_OUTPUT" ]; then
		printf '%s\n' "$DEFAULTS_OUTPUT" | sed 's/^/  /'
	fi
fi