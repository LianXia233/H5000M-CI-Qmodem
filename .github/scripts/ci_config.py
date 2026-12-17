#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (C) 2026 VIKINGYFY
"""CI 配置查询工具：读取 .github/ci-config.json（两个仓库共用同一份脚本）。

设计目的：把「构建矩阵 / 源码-分支映射 / 机型元数据」从工作流 YAML 中解耦，
工作流只负责编排，配置数据只有 ci-config.json 一个来源。

子命令：
  matrix    --workflow <名称>                     输出 GitHub Actions matrix JSON
  resolve   --config <名> [--source <仓库>] [--modem <模组>] [--format gha|env|json]
                                                  校验并解析单个构建目标
  modems                                          输出模组列表 JSON（无 modems 配置时输出 []）
  list-configs / list-sources                     逐行列出可用项
  setting   <键>                                  输出 settings 中的值
"""

import argparse
import json
import pathlib
import sys

CONFIG_PATH = pathlib.Path(__file__).resolve().parent.parent / "ci-config.json"


def fail(msg: str) -> "None":
    print(f"::error::{msg}", file=sys.stderr)
    sys.exit(1)


def load_config() -> dict:
    if not CONFIG_PATH.is_file():
        fail(f"未找到 CI 配置文件：{CONFIG_PATH}")
    try:
        data = json.loads(CONFIG_PATH.read_text(encoding="utf-8"))
    except json.JSONDecodeError as exc:
        fail(f"{CONFIG_PATH} 不是合法 JSON：{exc}")
    for key in ("settings", "sources", "configs"):
        if key not in data:
            fail(f"{CONFIG_PATH} 缺少顶层字段 {key}")
    return data


def branch_of(data: dict, source: str) -> str:
    entry = data["sources"].get(source)
    if entry is None:
        fail(f"未知源码仓库 {source!r}；可选：{', '.join(data['sources'])}")
    if isinstance(entry, dict):
        return entry["branch"]
    return str(entry)


def find_config(data: dict, name: str) -> dict:
    for cfg in data["configs"]:
        if cfg["name"] == name:
            return cfg
    fail(
        f"未知编译配置 {name!r}；可选："
        + ", ".join(c["name"] for c in data["configs"])
    )
    return {}


def resolve_target(data: dict, name: str, source: str = "", modem: str = "") -> dict:
    cfg = find_config(data, name)
    allowed = cfg.get("allowed_sources") or list(data["sources"].keys())
    chosen = source or cfg["source"]
    if chosen not in data["sources"]:
        fail(
            f"未知源码仓库 {chosen!r}；可选：{', '.join(allowed)}"
        )
    if chosen not in allowed:
        if cfg.get("pin_source"):
            print(
                f"::warning title=源码已固定::{name} 仅使用 {cfg['source']}，"
                f"已忽略所选 '{chosen}'",
                file=sys.stderr,
            )
            chosen = cfg["source"]
        else:
            fail(f"配置 {name} 不支持源码仓库 {chosen!r}；可选：{', '.join(allowed)}")

    modems = data.get("modems") or []
    resolved_modem = ""
    if modems:
        resolved_modem = modem or modems[0]
        if resolved_modem not in modems:
            fail(f"未知模组 {resolved_modem!r}；可选：{', '.join(modems)}")

    result = {
        "config": cfg["name"],
        "source": chosen,
        "branch": branch_of(data, chosen),
        "arch": cfg["arch"],
        "model": cfg["model"],
        "variant": cfg.get("variant", "default"),
        "info": chosen.split("/")[0],
        "modems": modems,
        "modem": resolved_modem,
    }
    return result


def cmd_matrix(data: dict, args: argparse.Namespace) -> None:
    include = []
    modems = data.get("modems") or []
    for cfg in data["configs"]:
        if cfg.get("workflow") != args.workflow:
            continue
        source = cfg["source"]
        entry = {
            "CONFIG": cfg["name"],
            "SOURCE": source,
            "BRANCH": branch_of(data, source),
        }
        if modems:
            for modem in modems:
                row = dict(entry)
                row["MODEM"] = modem
                include.append(row)
        else:
            include.append(entry)
    if not include:
        fail(f"ci-config.json 中没有 workflow={args.workflow!r} 的构建目标")
    print(json.dumps({"include": include}, ensure_ascii=False, separators=(",", ":")))


def cmd_resolve(data: dict, args: argparse.Namespace) -> None:
    r = resolve_target(data, args.config, args.source or "", args.modem or "")
    if args.format == "json":
        print(json.dumps(r, ensure_ascii=False))
        return
    if args.format == "gha":
        print(f"config={r['config']}")
        print(f"source={r['source']}")
        print(f"branch={r['branch']}")
        print(f"arch={r['arch']}")
        print(f"model={r['model']}")
        print(f"variant={r['variant']}")
        if r["modems"]:
            print("modems=" + json.dumps(r["modems"], separators=(",", ":")))
            print(f"modem={r['modem']}")
        return
    if args.format == "env":
        # 写入 $GITHUB_ENV 的字面 KEY=VALUE。注意：这不是 shell 代码，禁止用 eval 执行；
        # 模型名可能包含空格、括号或中文，调用方须逐行按首个 "=" 拆分后写入 GITHUB_ENV。
        values = {
            "WRT_ARCH": r["arch"],
            "WRT_MODEL": r["model"],
            "WRT_VARIANT": r["variant"],
            "WRT_INFO": r["info"],
        }
        for key, value in values.items():
            if "\n" in value or "\r" in value:
                fail(f"{key} 的值包含换行，无法写入 GITHUB_ENV")
            print(f"{key}={value}")
        return
    fail(f"不支持的输出格式：{args.format}")


def cmd_modems(data: dict, args: argparse.Namespace) -> None:
    print(json.dumps(data.get("modems") or [], separators=(",", ":")))


def cmd_setting(data: dict, args: argparse.Namespace) -> None:
    settings = data.get("settings", {})
    if args.key not in settings:
        fail(f"settings 中没有键 {args.key!r}")
    value = settings[args.key]
    if isinstance(value, (list, dict)):
        print(json.dumps(value, ensure_ascii=False, separators=(",", ":")))
    elif isinstance(value, bool):
        print("true" if value else "false")
    else:
        print(value)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)

    p_matrix = sub.add_parser("matrix")
    p_matrix.add_argument("--workflow", required=True)

    p_resolve = sub.add_parser("resolve")
    p_resolve.add_argument("--config", required=True)
    p_resolve.add_argument("--source", default="")
    p_resolve.add_argument("--modem", default="")
    p_resolve.add_argument("--format", choices=("gha", "env", "json"), default="json")

    sub.add_parser("modems")
    sub.add_parser("list-configs")
    sub.add_parser("list-sources")

    p_setting = sub.add_parser("setting")
    p_setting.add_argument("key")

    args = parser.parse_args()
    data = load_config()

    if args.command == "matrix":
        cmd_matrix(data, args)
    elif args.command == "resolve":
        cmd_resolve(data, args)
    elif args.command == "modems":
        cmd_modems(data, args)
    elif args.command == "list-configs":
        for cfg in data["configs"]:
            print(cfg["name"])
    elif args.command == "list-sources":
        for source in data["sources"]:
            print(source)
    elif args.command == "setting":
        cmd_setting(data, args)


if __name__ == "__main__":
    main()