#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (C) 2026 VIKINGYFY
# Actions 构建缓存清理（两个仓库共用同一份）。
#
# 用法：
#   cache-clean.sh            每个缓存前缀只保留最新一份，清理其余旧条目（默认，温和）
#   cache-clean.sh --all      清空仓库全部 Actions 缓存（彻底，下一次构建为冷编译）
#
# 说明：温和模式避免每周清空导致必然冷启动；未被使用的缓存 GitHub 会按 LRU 在 7 天后自动回收。
set -euo pipefail

MODE="keep-latest"
while [ $# -gt 0 ]; do
	case "$1" in
		--all) MODE="all" ;;
		--keep-latest) MODE="keep-latest" ;;
		*)
			echo "::error::未知参数：$1" >&2
			exit 2
			;;
	esac
	shift
done

REPO="${GITHUB_REPOSITORY:?GITHUB_REPOSITORY 未设置}"

if [ "$MODE" = "all" ]; then
	echo ">>> 清空仓库全部 Actions 缓存..."
	gh cache delete --all --repo "$REPO"
	echo "=== Cache cleanup done (all) ==="
	exit 0
fi

# rust-* 缓存键结构为 rust-<lock_hash>-<rustc_rel>，统一归入 rust 前缀；
# 其余（如 wrt-tc-<目标>-<源码>-<分支>-<hash> / wrt-dl-...）去掉最后一段哈希即分组前缀。
ids="$(gh cache list --repo "$REPO" --limit 100 --json id,key,createdAt \
	--jq 'def group_prefix: if .key | startswith("rust-") then "rust" else (.key | sub("-[^-]+$"; "")) end;
		sort_by(group_prefix, .createdAt)
		| group_by(group_prefix)
		| map(.[0:-1]) | add // []
		| .[].id')"

if [ -z "$ids" ]; then
	echo "没有需要清理的旧缓存，保留现有最新缓存用于增量编译。"
	exit 0
fi

for id in $ids; do
	echo "删除旧缓存：$id"
	gh cache delete "$id" --repo "$REPO" || true
done
echo "=== Cache cleanup done (keep-latest) ==="