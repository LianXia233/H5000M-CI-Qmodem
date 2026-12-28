#!/bin/sh
# modem-pro 宿主 rustup 交叉编译脚本（由 Scripts/Packages.sh 复制到 modem-pro feed 包目录）。
# 独立成脚本的原因：Build/Compile -> MODEMD/Compile 在 OpenWrt buildroot 中经历多层
# $(call ...) 展开，宏内写 $$VAR 会被二次展开吃掉变量名首字母；Makefile 宏里只传 make
# 变量参数、不内联任何 shell 变量，即可彻底避免转义层级问题。
set -eu

if [ "$#" -lt 7 ]; then
	echo "用法: $0 <PKG_BUILD_DIR> <RUST_TARGET> <CARGO_TARGET_DIR> <VERSION> <PKG_INSTALL_DIR> <CC> <AR>" >&2
	exit 2
fi

PKG_BUILD_DIR_ARG="$1"
RUST_TARGET="$2"
CARGO_TARGET_DIR="$3"
MODEMD_VERSION_VAL="$4"
PKG_INSTALL_DIR_ARG="$5"
TARGET_CC="$6"
TARGET_AR_BIN="$7"

RUSTUP_BIN="${MODEM_PRO_RUSTUP:-$(command -v rustup || true)}"
if [ -z "$RUSTUP_BIN" ] || [ ! -x "$RUSTUP_BIN" ]; then
	RUSTUP_BIN="$HOME/.cargo/bin/rustup"
fi
if [ ! -x "$RUSTUP_BIN" ]; then
	echo "ERROR: modem-pro: 找不到 rustup ($RUSTUP_BIN)" >&2
	exit 1
fi

CARGO_BIN="$("$RUSTUP_BIN" which cargo)"
RUSTC_BIN="$("$RUSTUP_BIN" which rustc)"
LDSYSROOT="$("$RUSTC_BIN" --print sysroot)"
HOST_TRIPLE="$("$RUSTC_BIN" -vV | sed -n 's/^host: //p')"
RUST_LLD="$LDSYSROOT/lib/rustlib/$HOST_TRIPLE/bin/rust-lld"

if [ ! -x "$CARGO_BIN" ] || [ ! -x "$RUSTC_BIN" ] || [ ! -x "$RUST_LLD" ]; then
	echo "ERROR: modem-pro: rustup 工具链解析失败 cargo=$CARGO_BIN rustc=$RUSTC_BIN rust-lld=$RUST_LLD" >&2
	exit 1
fi

echo "==> modem-pro: 使用 rustup 工具链 cargo=$CARGO_BIN rustc=$RUSTC_BIN lld=$RUST_LLD cc=$TARGET_CC"
cd "$PKG_BUILD_DIR_ARG/rust"
CARGO_HOME="${CARGO_HOME:-$HOME/.cargo}" \
RUSTC="$RUSTC_BIN" \
CC_aarch64_unknown_linux_musl="$TARGET_CC" \
AR_aarch64_unknown_linux_musl="$TARGET_AR_BIN" \
CARGO_TARGET_AARCH64_UNKNOWN_LINUX_MUSL_LINKER="$RUST_LLD" \
MODEMD_VERSION="$MODEMD_VERSION_VAL" \
	"$CARGO_BIN" build --release --locked \
		--target "$RUST_TARGET" \
		--target-dir "$CARGO_TARGET_DIR"

BIN_OUT="$CARGO_TARGET_DIR/$RUST_TARGET/release/modemd"
if [ ! -x "$BIN_OUT" ]; then
	echo "ERROR: modem-pro: cargo 未产出 $BIN_OUT" >&2
	exit 1
fi
install -d -m0755 "$PKG_INSTALL_DIR_ARG/bin"
install -m0755 "$BIN_OUT" "$PKG_INSTALL_DIR_ARG/bin/modemd"
