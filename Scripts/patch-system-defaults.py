#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (C) 2026 VIKINGYFY
"""编译期统一注入固件默认时区与 NTP 服务器。

背景：
  OpenWrt/ImmortalWrt 的 /etc/config/system 由 base-files 的
  `bin/config_generate` 在首次启动时生成（generate_static_system）。
  上游各分支的默认值不一致：
    - immortalwrt@master: timezone='GMT0' / zonename='UTC'，
      NTP 为 time.apple.com / time1.google.com / time.cloudflare.com / pool.ntp.org
    - VIKINGYFY@owrt:      timezone='CST-8' / zonename='Asia/Shanghai'，
      NTP 为 ntp.tencent.com / ntp.aliyun.com / ntp.ntsc.ac.cn / cn.ntp.org.cn
  且 board.json 里若带 timezone / ntpserver 字段，还会在静态默认值之后二次覆盖。

本脚本把 generate_static_system() 内的时区与 NTP 列表统一改写为构建期配置
（默认北京时间 CST-8 / Asia/Shanghai，NTP 仅保留三个指定服务器），并屏蔽
board.json 的二次覆盖，保证不同源码分支产出的固件出厂行为一致。

幂等：重复执行只替换为同一结果；上游改写法导致无法定位时直接失败，
绝不静默产出一份仍是 UTC / 其他 NTP 的固件。
"""

import argparse
import os
import pathlib
import re
import shutil
import subprocess
import sys

DEFAULT_TIMEZONE = "CST-8"
DEFAULT_ZONENAME = "Asia/Shanghai"
DEFAULT_NTP_SERVERS = "ntp.tencent.com time.cloudflare.com ntp.aliyun.com"

# 用于屏蔽 board.json 覆盖的占位字段名（board.json 中不会存在该键）
IGNORED_KEY = "__ci_ignored_board_override__"


def fail(msg: str) -> "None":
    print(f"::error::{msg}", file=sys.stderr)
    sys.exit(1)


def parse_args() -> argparse.Namespace:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument(
        "--file",
        default="./package/base-files/files/bin/config_generate",
        help="config_generate 路径（默认相对当前 OpenWrt 源码树根目录）",
    )
    p.add_argument("--timezone", default=os.environ.get("WRT_TIMEZONE", DEFAULT_TIMEZONE))
    p.add_argument("--zonename", default=os.environ.get("WRT_ZONENAME", DEFAULT_ZONENAME))
    p.add_argument(
        "--ntp-servers",
        default=os.environ.get("WRT_NTP_SERVERS", DEFAULT_NTP_SERVERS),
        help="空格分隔的 NTP 服务器列表",
    )
    return p.parse_args()


def validate(args: argparse.Namespace) -> list:
    tz = args.timezone.strip()
    zn = args.zonename.strip()
    if not re.fullmatch(r"[A-Za-z0-9_+\-/:]+", tz):
        fail(f"WRT_TIMEZONE 含非法字符：{tz!r}（示例：CST-8）")
    if not re.fullmatch(r"[A-Za-z0-9_+\-/]+", zn):
        fail(f"WRT_ZONENAME 含非法字符：{zn!r}（示例：Asia/Shanghai）")
    servers = [s for s in re.split(r"[\s,]+", args.ntp_servers.strip()) if s]
    if not servers:
        fail("WRT_NTP_SERVERS 为空：至少需要配置一个 NTP 服务器")
    for s in servers:
        if not re.fullmatch(r"[A-Za-z0-9.-]+", s):
            fail(f"WRT_NTP_SERVERS 含非法主机名：{s!r}")
    if len(set(servers)) != len(servers):
        fail(f"WRT_NTP_SERVERS 存在重复项：{' '.join(servers)}")
    return servers


def locate_function(lines: list) -> tuple:
    """返回 generate_static_system() 函数体的 [start, end) 行号区间。"""
    start = None
    for i, line in enumerate(lines):
        if re.match(r"^generate_static_system\s*\(\)\s*\{\s*$", line):
            start = i
            break
    if start is None:
        fail("config_generate 中未找到 generate_static_system()（上游结构已变化）")
    end = None
    for j in range(start + 1, len(lines)):
        if lines[j].rstrip("\r\n") == "}":
            end = j
            break
    if end is None:
        fail("generate_static_system() 未正常闭合（上游结构已变化）")
    return start, end


def main() -> None:
    args = parse_args()
    servers = validate(args)
    path = pathlib.Path(args.file)
    if not path.is_file():
        fail(f"未找到 {path}：源码树缺少 base-files/config_generate")

    original = path.read_text(encoding="utf-8")
    lines = original.splitlines(keepends=True)
    start, end = locate_function(lines)

    body = lines[start:end]
    timezone_re = re.compile(r"^(\s*)set system\.@system\[-1\]\.timezone='[^']*'\s*$")
    zonename_re = re.compile(r"^(\s*)set system\.@system\[-1\]\.zonename='[^']*'\s*$")
    ntp_re = re.compile(r"^\s*add_list system\.ntp\.server='[^']*'\s*$")

    tz_count = zn_count = 0
    ntp_indent = "\t\t"
    new_body = []
    inserted = False

    def insert_ntp(out: list) -> None:
        nonlocal inserted
        if inserted:
            return
        out.append(f"{ntp_indent}add_list system.ntp.server='{servers[0]}'\n")
        for s in servers[1:]:
            out.append(f"{ntp_indent}add_list system.ntp.server='{s}'\n")
        inserted = True

    for line in body:
        m = timezone_re.match(line)
        if m:
            tz_count += 1
            new_body.append(f"{m.group(1)}set system.@system[-1].timezone='{args.timezone.strip()}'\n")
            continue
        m = zonename_re.match(line)
        if m:
            zn_count += 1
            new_body.append(f"{m.group(1)}set system.@system[-1].zonename='{args.zonename.strip()}'\n")
            continue
        if ntp_re.match(line):
            m_indent = re.match(r"^(\s*)", line)
            if m_indent and len(m_indent.group(1)) > len(ntp_indent):
                ntp_indent = m_indent.group(1)
            insert_ntp(new_body)
            continue
        new_body.append(line)

    if tz_count != 1:
        fail(f"generate_static_system() 中 timezone 默认值出现 {tz_count} 次（期望 1 次），拒绝继续")
    if zn_count != 1:
        fail(f"generate_static_system() 中 zonename 默认值出现 {zn_count} 次（期望 1 次），拒绝继续")
    if not inserted:
        fail("generate_static_system() 中未找到 add_list system.ntp.server 默认值，拒绝继续")

    # 屏蔽 board.json 的 timezone / ntpserver 二次覆盖：
    # 只替换判定条件里的字段名，不改动块结构（原值仅作静态默认）。
    body_text = "".join(new_body)
    before_guard = body_text
    body_text = body_text.replace(
        "if json_get_var timezone timezone; then",
        f"if json_get_var timezone {IGNORED_KEY}; then",
    )
    body_text = body_text.replace(
        "if json_is_a ntpserver array; then",
        f"if json_is_a {IGNORED_KEY} array; then",
    )
    if body_text == before_guard and IGNORED_KEY not in body_text:
        fail("generate_static_system() 中未找到 board.json 的 timezone/ntpserver 覆盖块（上游结构已变化）")

    # 自检：函数体内不得再残留其它 NTP 服务器字面量
    remaining = re.findall(r"add_list system\.ntp\.server='([^']*)'", body_text)
    if remaining != servers:
        fail(f"NTP 服务器列表自检失败：实际 {remaining}，期望 {servers}")
    leftovers = re.findall(r"ntp\.tencent\.com|time\.cloudflare\.com|ntp\.aliyun\.com|ntp\.ntsc\.ac\.cn|cn\.ntp\.org\.cn|time\.apple\.com|time1?\.google\.com|pool\.ntp\.org", body_text)
    for s in servers:
        while s in leftovers:
            leftovers.remove(s)
    if leftovers:
        fail(f"generate_static_system() 中仍残留未清理的 NTP 服务器：{sorted(set(leftovers))}")

    new_lines = lines[:start] + body_text.splitlines(keepends=True) + lines[end:]
    new_text = "".join(new_lines)
    changed = new_text != original
    if changed:
        path.write_text(new_text, encoding="utf-8")

    # 语法自检：写坏时在编译前就失败
    sh_bin = shutil.which("sh") or shutil.which("bash")
    if sh_bin:
        res = subprocess.run([sh_bin, "-n", str(path)], capture_output=True, text=True)
        if res.returncode != 0:
            fail("patch 后的 config_generate 语法检查失败：" + res.stderr.strip())

    print(
        "patch-system-defaults: {}（timezone={} zonename={} ntp={}）".format(
            "已更新" if changed else "已是目标状态",
            args.timezone.strip(),
            args.zonename.strip(),
            " ".join(servers),
        )
    )


if __name__ == "__main__":
    main()