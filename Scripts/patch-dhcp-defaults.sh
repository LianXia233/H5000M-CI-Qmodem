#!/bin/bash
# SPDX-License-Identifier: MIT
# 修复上游 dnsmasq 自 2026-12-22 引入的后台 DHCP 冲突探测在并发重载 / 探测子进程中断时
# 丢失 dhcp-range、导致 LAN 客户端只能获取 IPv6 而无法获取 IPv4 的问题。
# 调用前提：工作目录为 OpenWrt 源码根目录（Settings.sh / apply-build-settings.sh 均满足）。

set -e

dhcp_info() { echo "[dhcp-defaults] $*"; }
dhcp_fail() { echo "::error::$*" >&2; exit 1; }

[ -d "./package" ] || dhcp_fail "当前目录不是 OpenWrt 源码根目录：$(pwd)"

# ---- 1. dnsmasq.init 防御性补丁：清理已死亡探测遗留的 .probing 标记 ----
DNSMASQ_INIT="./package/network/services/dnsmasq/files/dnsmasq.init"
if [ -f "$DNSMASQ_INIT" ]; then
	if grep -q '^dhcp_check()' "$DNSMASQ_INIT" && grep -q 'dhcp_probe_running "\$ifname" && return 2' "$DNSMASQ_INIT"; then
		python3 - "$DNSMASQ_INIT" <<'PYEOF'
import re
import sys

path = sys.argv[1]
text = open(path, encoding="utf-8").read()
marker = 'dhcp_probe_running "$ifname" && return 2\n'
addition = '\t# Drop orphaned probe marker left by a killed/interrupted probe before starting a fresh one.\n\trm -f "$DHCPPROBEDIR/$ifname.probing"\n'

m = re.search(r"^dhcp_check\(\) \{.*?^\}\n", text, flags=re.S | re.M)
if not m:
    raise SystemExit("dnsmasq.init 中未找到完整的 dhcp_check() 函数")
func = m.group(0)
if 'rm -f "$DHCPPROBEDIR/$ifname.probing"' in func:
    print("dnsmasq.init dhcp_check 清理补丁已存在，跳过")
else:
    if marker not in func:
        raise SystemExit("dnsmasq.init dhcp_check 中未命中探测分支，拒绝静默跳过")
    new_func = func.replace(marker, marker + addition, 1)
    new_text = text[:m.start()] + new_func + text[m.end():]
    open(path, "w", encoding="utf-8").write(new_text)
    print("dnsmasq.init: 已在 dhcp_check 中注入残留 .probing 清理")
PYEOF
		bash -n "$DNSMASQ_INIT" || dhcp_fail "$DNSMASQ_INIT 补丁后语法检查失败"
	else
		dhcp_info "当前 dnsmasq.init 未包含后台 DHCP 探测逻辑，跳过源码补丁"
	fi
else
	dhcp_info "未找到 $DNSMASQ_INIT，跳过 dnsmasq.init 补丁（仅注入 uci-defaults）"
fi

# ---- 2. 首启 preinit uci-defaults：LAN DHCP 直接以权威模式启动 ----
# uci-defaults 在 preinit 阶段、dnsmasq 首次启动前执行，且 sysupgrade 保留配置升级后同样会执行。
# force=1 使 dnsmasq 跳过易受并发重载影响的后台 udhcpc 冲突探测，每次启动/重载都同步生成 dhcp-range。
DHCP_SEED_DIR="./files/etc/uci-defaults"
DHCP_SEED="$DHCP_SEED_DIR/99zz-dhcp-lan-defaults"
mkdir -p "$DHCP_SEED_DIR"
cat > "$DHCP_SEED" <<'UCIDEFEOF'
#!/bin/sh
# 出厂 LAN DHCP 默认值：由构建脚本 patch-dhcp-defaults.sh 生成，勿手改。
# 只处理绑定在 interface 'lan' 上的真实 dhcp section，绝不动 wan 等其他接口。
set -e
command -v uci >/dev/null 2>&1 || exit 0
uci -q show dhcp >/dev/null 2>&1 || exit 0

LAN_SECS=""
for sec in $(uci -q show dhcp 2>/dev/null | sed -n 's/^dhcp\.\([^.=]*\)=dhcp$/\1/p'); do
	[ "$(uci -q get "dhcp.$sec.interface" 2>/dev/null)" = "lan" ] && LAN_SECS="$LAN_SECS $sec"
done

for sec in $LAN_SECS; do
	uci -q set "dhcp.$sec.dhcpv4=server"
	uci -q set "dhcp.$sec.ignore=0"
	uci -q set "dhcp.$sec.force=1"
	[ -n "$(uci -q get "dhcp.$sec.start" 2>/dev/null)" ] || uci -q set "dhcp.$sec.start=100"
	[ -n "$(uci -q get "dhcp.$sec.limit" 2>/dev/null)" ] || uci -q set "dhcp.$sec.limit=150"
	[ -n "$(uci -q get "dhcp.$sec.leasetime" 2>/dev/null)" ] || uci -q set "dhcp.$sec.leasetime=12h"
done
uci -q commit dhcp
exit 0
UCIDEFEOF
chmod +x "$DHCP_SEED"
sh -n "$DHCP_SEED" || dhcp_fail "生成的 $DHCP_SEED 语法检查失败"
dhcp_info "已生成 $DHCP_SEED 与 dnsmasq.init 防御补丁"
