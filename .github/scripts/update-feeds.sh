#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (C) 2026 VIKINGYFY
# 更新 feeds 并就地刷新已知会阻塞编译的上游补丁（两个仓库共用同一份）。
# 所有 workaround 都带明确条件：命中才处理，上游修复后自动让位。
set -euo pipefail

WORKSPACE="${GITHUB_WORKSPACE:-$(pwd)}"
[ -d "$WORKSPACE/wrt" ] || { echo "::error::$WORKSPACE/wrt 不存在"; exit 1; }
cd "$WORKSPACE/wrt"

echo "==> feeds update / install"
./scripts/feeds update -a
./scripts/feeds install -a

# 2026-10-17：immortalwrt/packages 合并官方源后 miniupnpd 升到 2.3.11，
# 020 / 030 补丁已被上游吸收，继续打会中断所有平台编译，直接删除。
for PATCH in \
	feeds/packages/net/miniupnpd/patches/020-descr-filter-fix.patch \
	feeds/packages/net/miniupnpd/patches/030-allow-private-fix.patch; do
	if [ -f "$PATCH" ]; then
		rm -f "$PATCH"
		echo "Removed obsolete miniupnpd patch $(basename "$PATCH") (merged upstream in miniupnpd 2.3.11)"
	fi
done

# 2026-10-17：040-improve-logging.patch 基于 2.3.x 旧版编写，用仓库内针对 2.3.11
# 重新生成的等价补丁原地替换（上游刷新后可移除）。
REPO_PATCH_040="$WORKSPACE/Scripts/patches/miniupnpd-040-improve-logging-2.3.11.patch"
if [ -f feeds/packages/net/miniupnpd/patches/040-improve-logging.patch ] && [ -f "$REPO_PATCH_040" ]; then
	cp -f "$REPO_PATCH_040" feeds/packages/net/miniupnpd/patches/040-improve-logging.patch
	echo "Refreshed miniupnpd patch 040-improve-logging.patch for miniupnpd 2.3.11"
fi

# 2026-11-15：官方源把 firewall4 升到 2026.11.08~3722eadc 但自带 fullcone 补丁仍是
# 10-29 版；条件同时绑定源与 PKG_SOURCE_VERSION，上游再次升级或刷新补丁后自动让位。
REPO_PATCH_FW4="$WORKSPACE/Scripts/patches/firewall4/001-firewall4-add-support-for-fullcone-nat.patch"
if [ "${WRT_SOURCE:-}" = "immortalwrt/immortalwrt" ] && \
	grep -q '^PKG_SOURCE_VERSION:=3722eadc088c3ab81389596ca9796112b436583a' \
		package/network/config/firewall4/Makefile 2>/dev/null && \
	[ -f "$REPO_PATCH_FW4" ]; then
	cp -f "$REPO_PATCH_FW4" \
		package/network/config/firewall4/patches/001-firewall4-add-support-for-fullcone-nat.patch
	echo "Refreshed firewall4 fullcone patch for 2026.11.08~3722eadc"
fi

echo "==> feeds updated"