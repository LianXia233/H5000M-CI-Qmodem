#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (C) 2026 VIKINGYFY
# Release 清理统一入口（WRT-CORE 发布后清理 与 Auto-Clean 手动清理共用）
#
# 模式：
#   --group-prefix <前缀> --keep-tag <标签>
#       删除所有以 <前缀> 开头的 Release，但保留 <标签>（本次刚发布的版本）。
#   --keep-latest
#       按「标签去掉末尾时间戳 -YY.MM.DD-HH.MM.SS」分组，每组保留最新一个 Release。
#   --all
#       删除全部非草稿 Release。
#
# 需要环境变量 GH_TOKEN（或已登录的 gh CLI）与 GITHUB_REPOSITORY。
set -euo pipefail

MODE=""
GROUP_PREFIX=""
KEEP_TAG=""

while [ $# -gt 0 ]; do
	case "$1" in
		--all) MODE="all" ;;
		--keep-latest) MODE="keep-latest" ;;
		--group-prefix)
			MODE="group-prefix"
			GROUP_PREFIX="${2:?--group-prefix 需要参数}"
			shift
			;;
		--keep-tag)
			KEEP_TAG="${2:?--keep-tag 需要参数}"
			shift
			;;
		*)
			echo "::error::未知参数：$1" >&2
			exit 2
			;;
	esac
	shift
done

case "$MODE" in
	all | keep-latest) ;;
	group-prefix)
		[ -n "$GROUP_PREFIX" ] || { echo "::error::--group-prefix 不能为空" >&2; exit 2; }
		;;
	*)
		echo "::error::必须指定 --all / --keep-latest / --group-prefix 之一" >&2
		exit 2
		;;
esac

REPO="${GITHUB_REPOSITORY:?GITHUB_REPOSITORY 未设置}"
ALL="$(mktemp)"
trap 'rm -f "$ALL"' EXIT

# 分页拉取全部非草稿 Release（先取全量再删，避免边翻页边删除漏项）
PAGE=1
while :; do
	DATA="$(gh api "repos/${REPO}/releases?per_page=100&page=${PAGE}" \
		--jq '.[] | select(.draft==false) | "\(.id)\t\(.tag_name)\t\(.published_at)"')"
	[ -z "$DATA" ] && break
	printf '%s\n' "$DATA" >> "$ALL"
	PAGE=$((PAGE + 1))
done

TOTAL=$(wc -l < "$ALL" | tr -d ' ')
echo ">>> Release 清理开始（模式=${MODE}，共 ${TOTAL} 个非草稿 Release）"

KEEP_IDS=""
if [ "$MODE" = "keep-latest" ]; then
	# 按发布时间降序，同一分组键只取第一条（最新）
	KEEP_IDS="$(sort -t $'\t' -k3,3r "$ALL" | awk -F'\t' '
		{
			t = $2
			sub(/-[0-9][0-9]\.[0-9][0-9]\.[0-9][0-9]-[0-9][0-9]\.[0-9][0-9]\.[0-9][0-9]$/, "", t)
			if (!seen[t]++) print $1
		}')"
	echo "keep-latest: 每组保留最新一个，共保留 $(printf '%s\n' "$KEEP_IDS" | sed '/^$/d' | wc -l | tr -d ' ') 个"
fi

DELETED=0
while IFS=$'\t' read -r RID RTAG _PUBLISHED; do
	[ -z "${RID:-}" ] && continue

	case "$MODE" in
		all) ;;
		keep-latest)
			if printf '%s\n' "$KEEP_IDS" | grep -qx "${RID}"; then
				echo "  [keep]   ${RTAG} (id=${RID})"
				continue
			fi
			;;
		group-prefix)
			case "$RTAG" in
				"$GROUP_PREFIX"*) ;;
				*) continue ;;
			esac
			if [ -n "$KEEP_TAG" ] && [ "$RTAG" = "$KEEP_TAG" ]; then
				echo "  [keep]   ${RTAG} (id=${RID})"
				continue
			fi
			;;
	esac

	echo "  [delete] ${RTAG} (id=${RID})"
	gh api "repos/${REPO}/releases/${RID}" -X DELETE --silent || true
	# 二次确认：部分情况下 Tag 不会随 Release 自动删除
	gh api "repos/${REPO}/git/refs/tags/${RTAG}" -X DELETE --silent 2>/dev/null || true
	DELETED=$((DELETED + 1))
done < "$ALL"

echo "=== Release 清理完成：删除 ${DELETED} 个，模式=${MODE} ==="