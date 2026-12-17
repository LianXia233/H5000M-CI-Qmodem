#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (C) 2026 VIKINGYFY
# 编译环境统一初始化（两个仓库共用同一份）：
#   1. 清理托管 runner 预装大件，腾出根分区空间；
#   2. 配置 apt 传输超时保护并切换实测吞吐最优的镜像源；
#   3. 安装基础编译依赖；
#   4. 下载并执行上游 init_build_environment.sh（带重试与换源重试）；
#   5. 统一时区为北京时间（Asia/Shanghai）并挂载 /mnt/build_wrt。
#
# 依赖前置步骤已用 FluxDown 把 init_build_environment.sh 落到 /tmp。
set -euo pipefail

WORKSPACE="${GITHUB_WORKSPACE:-$(pwd)}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
INIT_SCRIPT="/tmp/init_build_environment.sh"
INIT_ATTEMPTS="${WRT_INIT_ATTEMPTS:-2}"
INIT_TIMEOUT="${WRT_INIT_TIMEOUT:-1200}"
export DEBIAN_FRONTEND=noninteractive

log() { echo "==> $*"; }

log "释放 runner 预装大件（dotnet / android / ghc / CodeQL 等）"
sudo rm -rf /usr/share/dotnet /usr/local/lib/android /opt/ghc \
	/opt/hostedtoolcache/CodeQL /opt/hostedtoolcache/node /opt/hostedtoolcache/go \
	/usr/local/share/boost /usr/local/.ghcup /opt/az /opt/microsoft /usr/share/swift \
	/usr/local/lib/node_modules /usr/lib/google-cloud-sdk 2>/dev/null || true
sudo docker image prune --all --force >/dev/null 2>&1 || true
df -h / /mnt 2>/dev/null || df -h /

# 托管 runner 出口网络偶发抖动：给 apt 传输加硬超时与重试，卡住时快速失败并留日志，
# 而不是拖成 job "lost communication"。
sudo tee /etc/apt/apt.conf.d/99-ci-transfer-guard >/dev/null <<'EOF'
Acquire::http::Timeout "20";
Acquire::https::Timeout "20";
Acquire::Retries "3";
Acquire::http::Pipeline-Depth "0";
DPkg::Lock::Timeout "120";
EOF

log "清理无关预装包与失效 apt 源"
timeout 300 sudo -E apt -yqq purge firefox || echo "::warning::purge firefox 失败，忽略"
# GitHub runner 预置的 google-chrome 源镜像偶发哈希不一致，会让 apt update 退出 100
sudo rm -f /etc/apt/sources.list.d/google-chrome*.list

log "选择 apt 镜像源（实测可持续吞吐）"
bash "$SCRIPT_DIR/select-apt-mirror.sh" || true
timeout 240 sudo -E apt -yqq update || timeout 240 sudo -E apt -yqq update
sudo -E apt -yqq autoclean || true
sudo -E apt -yqq clean || true

log "安装基础依赖（dos2unix / libfuse-dev / ccache / gettext）"
if ! timeout 600 sudo -E apt -yqq install dos2unix libfuse-dev ccache gettext; then
	echo "::warning::首次安装基础依赖失败，重新换源后重试"
	bash "$SCRIPT_DIR/select-apt-mirror.sh" || true
	timeout 240 sudo -E apt -yqq update || true
	sudo dpkg --configure -a || true
	timeout 600 sudo -E apt -yqq install dos2unix libfuse-dev ccache gettext
fi

log "校验上游 init_build_environment.sh"
[ -s "$INIT_SCRIPT" ] || { echo "::error::$INIT_SCRIPT 缺失或为空"; exit 1; }
wc -c "$INIT_SCRIPT"
[ "$(stat -c%s "$INIT_SCRIPT")" -gt 2000 ] || {
	echo "::error::init_build_environment.sh looks truncated"
	exit 1
}
# 上游 check_system() 代号白名单只到 noble，26.04 会直接 exit 1；注入幂等兼容补丁
python3 "$SCRIPT_DIR/patch-init-env.py"

log "执行上游 init_build_environment.sh（最多 ${INIT_ATTEMPTS} 次，单次 ${INIT_TIMEOUT}s）"
INIT_OK=0
for i in $(seq 1 "$INIT_ATTEMPTS"); do
	if [ "$i" -gt 1 ]; then
		# 链路退化是实时的：重试必须重新实测换源，而不是原路重走
		bash "$SCRIPT_DIR/select-apt-mirror.sh" || true
		sudo dpkg --configure -a || true
		timeout 240 sudo -E apt -yqq update || true
	fi
	# sudo 在前：timeout 与 apt 同组，超时信号才能命中 apt 子进程（不能写成 timeout sudo ...）
	if sudo -E timeout --kill-after=30 "$INIT_TIMEOUT" bash "$INIT_SCRIPT"; then
		INIT_OK=1
		break
	fi
	echo "init_build_environment attempt ${i} failed or timed out" >&2
	pgrep -a apt || true
	sleep 10
done
if [ "$INIT_OK" != "1" ]; then
	echo "::error::init_build_environment failed ${INIT_ATTEMPTS} times; aborting to avoid wasting build time"
	exit 1
fi

log "设置 runner 默认时区为北京时间（Asia/Shanghai）"
sudo -E systemctl daemon-reload || true
sudo -E timedatectl set-timezone "Asia/Shanghai" || true
date '+runner local time: %Y-%m-%d %H:%M:%S %Z'

log "准备构建目录 /mnt/build_wrt"
sudo mkdir -p /mnt/build_wrt
sudo chown "$USER:$USER" /mnt/build_wrt
sudo ln -sfn /mnt/build_wrt "$WORKSPACE/wrt"
df -h / /mnt 2>/dev/null || df -h /