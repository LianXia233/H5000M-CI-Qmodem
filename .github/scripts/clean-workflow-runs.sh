#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (C) 2026 VIKINGYFY
# 清理超过指定天数的已完成 Actions 运行记录（两个仓库共用同一份）。
# 用法：clean-workflow-runs.sh [--days 30]
set -euo pipefail

DAYS=30
while [ $# -gt 0 ]; do
	case "$1" in
		--days)
			DAYS="${2:?--days 需要参数}"
			shift
			;;
		*)
			echo "::error::未知参数：$1" >&2
			exit 2
			;;
	esac
	shift
done
case "$DAYS" in
	'' | *[!0-9]*) echo "::error::--days 必须为正整数：$DAYS" >&2; exit 2 ;;
esac

REPO="${GITHUB_REPOSITORY:?GITHUB_REPOSITORY 未设置}"
CUTOFF_DATE="$(TZ="${TZ:-Asia/Shanghai}" date -d "${DAYS} days ago" +%Y-%m-%d)"
echo "Deleting workflow runs older than ${CUTOFF_DATE} (${DAYS} days)..."

WORKFLOWS="$(gh api "repos/${REPO}/actions/workflows" --jq '.workflows[].id')"
for WF_ID in ${WORKFLOWS}; do
	OLD_RUNS="$(gh api "repos/${REPO}/actions/workflows/${WF_ID}/runs?per_page=100&status=completed" \
		--jq ".workflow_runs | map(select(.created_at < \"${CUTOFF_DATE}\")) | .[].id")"
	for RUN_ID in ${OLD_RUNS}; do
		echo "  Deleting run ${RUN_ID}..."
		gh api "repos/${REPO}/actions/runs/${RUN_ID}" -X DELETE --silent || true
	done
done

echo "=== Workflow cleanup done ==="