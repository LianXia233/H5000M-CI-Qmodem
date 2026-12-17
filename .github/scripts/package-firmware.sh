#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (C) 2026 VIKINGYFY
# 产物挑选、重命名与 SHA256 表生成（H5000M-CI-Qmodem）。
# 命名规则（保持既有输出不变）：
#   <WRT_CONFIG>-<WRT_ARCH>-<YY.MM.DD>-<镜像类型>.<扩展名>
# Release 标签仍由 WRT-CORE 的 Release 步骤生成，不在本脚本内改写。
set -euo pipefail

WORKSPACE="${GITHUB_WORKSPACE:-$(pwd)}"
cd "$WORKSPACE/wrt"
mkdir -p ./upload/

# 产物统一命名：<机型>-<模组插件>-<架构>-<编译日期>-<镜像类型>.<扩展名>
# 只发布「可直接刷写的完整固件」，白名单 slug：
#   sysupgrade / factory / combined(-efi) / image(-efi)
# 过滤：manifest、config.txt、kernel.bin、rootfs.*、targz-rootfs.* 等散件。
if [[ "${WRT_TEST:-}" != 'true' ]]; then
	echo "WRT_KVER=$(find ./bin/targets/ -type f -name "*.manifest" -exec grep -oP '^kernel - \K[\d\.]+' {} \;)" >> "$GITHUB_ENV"
	echo "WRT_LIST=$(find ./bin/targets/ -type f -name "*.manifest" -exec grep -oP '^luci-(app|theme)[^ ]*' {} \; | tr '\n' ' ')" >> "$GITHUB_ENV"

	find ./bin/targets/ -iregex ".*\(buildinfo\|json\|sha256sums\|packages\)$" -exec rm -rf {} +

	for FILE in $(find ./bin/targets/ -type f -iname "*$WRT_TARGET*"); do
		EXT=$(basename "$FILE" | cut -d '.' -f 2-)
		NAME=$(basename "$FILE" | cut -d '.' -f 1 | grep -io "\($WRT_TARGET\).*")

		# 剥掉平台 / 设备 / squashfs 前缀，只留能区分镜像格式的短标识
		IMG_SLUG="$(printf '%s' "$NAME" | sed -E \
			-e 's/^mediatek-filogic-(hiveton_h5000m|airpi_ap3000m)-//' \
			-e 's/^x86-64-generic-//' \
			-e 's/^mediatek-filogic-//' \
			-e 's/^x86-64-//' \
			-e 's/^squashfs-//')"
		case "$IMG_SLUG" in
			sysupgrade | factory | combined | combined-efi | image | image-efi)
				# <机型>-<变体>-<架构>-<YY.MM.DD>-<类型>.<ext>
				NEW_FILE="$WRT_CONFIG-$WRT_ARCH-$WRT_DATE_DOT-$IMG_SLUG.$EXT"
				# 架构段自检：按已知前后缀精确剥离（WRT_ARCH 自身可能带连字符）
				FILE_ARCH="${NEW_FILE#"$WRT_CONFIG"-}"
				FILE_ARCH="${FILE_ARCH%%"-"$WRT_DATE_DOT"-"*}"
				if [ "$FILE_ARCH" != "$WRT_ARCH" ]; then
					echo "::error::产物架构段 [$FILE_ARCH] 与 WRT_ARCH [$WRT_ARCH] 不一致（文件=$NEW_FILE）"
					exit 1
				fi
				mv -f "$FILE" ./upload/"$NEW_FILE"
				echo "[keep]   $(basename "$FILE") -> $NEW_FILE"
				;;
			*)
				echo "[filter] $(basename "$FILE") (slug=${IMG_SLUG:-空})"
				;;
		esac
	done

	# 发布前自检：upload 必须非空，且每个文件都命中固件文件名白名单
	UPLOAD_COUNT=$(find ./upload/ -maxdepth 1 -type f | wc -l)
	if [ "$UPLOAD_COUNT" -eq 0 ]; then
		echo "::error::upload 为空，未产出任何完整固件，拒绝发布"
		exit 1
	fi
	for f in ./upload/*; do
		[ -f "$f" ] || continue
		case "$(basename "$f")" in
			*-sysupgrade.bin | *-factory.bin | *-combined.img.gz | *-combined.vmdk | *-combined-efi.img.gz | *-combined-efi.vmdk | *-image.iso | *-image-efi.iso) ;;
			*) echo "::error::upload 出现非固件文件：$(basename "$f")"; exit 1 ;;
		esac
	done
	echo "=== 待发布固件（$UPLOAD_COUNT 个）==="
	ls -lh ./upload/

	# 固件 SHA256 表写入 Release 正文（标准 sha256sum 格式，不新增资产）
	{
		echo "WRT_SHA256_TABLE<<WRT_SHA256_EOF"
		echo ""
		echo "### 固件校验（SHA256）"
		echo ""
		echo '```'
		( cd ./upload && sha256sum * )
		echo '```'
		echo "WRT_SHA256_EOF"
	} >> "$GITHUB_ENV"

	make clean -j"$(nproc)"
fi