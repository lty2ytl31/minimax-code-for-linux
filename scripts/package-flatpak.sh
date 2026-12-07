#!/usr/bin/env bash
# 生成 Flatpak 单文件包（.flatpak），支持 x86_64 / aarch64。
set -euo pipefail
source "$(dirname "$0")/common.sh"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="${WORK:-$ROOT/work}"
ARCH="$(detect_arch)"
FLATARCH="$ARCH"
APP="${INSTALL_DIR:-$ROOT/output/linux-app-$ARCH}"
VERSION="$(cat "$APP/VERSION" 2>/dev/null || fetch_version)"
OUTDIR="${OUTDIR:-$ROOT/dist}"
REPO="$WORK/flatpak-repo-$ARCH"
BUILD="$WORK/flatpak-build-$ARCH"
APPID="com.minimax.Code"
RUNTIME_VER="${FLATPAK_RUNTIME_VER:-24.08}"

mkdir -p "$OUTDIR"
command -v flatpak >/dev/null || die "缺少 flatpak"
[[ -f "$APP/electron" ]] || die "请先运行 build-linux-app.sh"

log "[$ARCH] 构建 flatpak ($FLATARCH), 版本 $VERSION"

# 准备 flathub 运行时（build-bundle 需要 runtime ref）
flatpak remote-add --if-not-exists --user flathub \
    https://dl.flathub.org/repo/flathub.flatpakrepo 2>/dev/null || true
flatpak install --user -y flathub \
    "org.freedesktop.Platform/$FLATARCH/$RUNTIME_VER" \
    "org.freedesktop.Sdk/$FLATARCH/$RUNTIME_VER" >/dev/null 2>&1 || \
    log "运行时安装警告（可能已存在或部分失败）"
# 确认 SDK 可用
flatpak info "org.freedesktop.Sdk/$FLATARCH/$RUNTIME_VER" >/dev/null 2>&1 || \
    flatpak install --user -y flathub "org.freedesktop.Sdk/$FLATARCH/$RUNTIME_VER" >/dev/null 2>&1 || true

rm -rf "$REPO" "$BUILD"
mkdir -p "$REPO"

# flatpak build-init 初始化构建目录（build-finish 的前提）
flatpak build-init "$BUILD" "$APPID" \
    "org.freedesktop.Sdk/$FLATARCH/$RUNTIME_VER" \
    "org.freedesktop.Platform/$FLATARCH/$RUNTIME_VER" "$VERSION" \
    --arch="$FLATARCH"

# 应用装进 flatpak 的 /app 前缀
python3 - "$APP" "$BUILD/files" <<'PY'
import os, shutil, sys
src, dst = sys.argv[1], sys.argv[2]
for name in os.listdir(src):
    if name in ('VERSION', 'ARCH'):
        continue
    s, d = os.path.join(src, name), os.path.join(dst, name)
    if os.path.isdir(s):
        shutil.copytree(s, d, dirs_exist_ok=True, symlinks=True)
    else:
        shutil.copy2(s, d, follow_symlinks=False)
        if name in ('electron', 'chrome-sandbox', 'chrome_crashpad_handler'):
            os.chmod(d, 0o755)
PY

mkdir -p "$BUILD/files/bin" "$BUILD/files/share/applications" \
          "$BUILD/files/share/icons/hicolor/256x256/apps"
install -Dm755 "$ROOT/launcher/minimax-code" "$BUILD/files/bin/minimax-code"
install -Dm644 "$ROOT/launcher/minimax-code.desktop" \
    "$BUILD/files/share/applications/$APPID.desktop"
install -Dm644 "$ROOT/assets/minimax-code.png" \
    "$BUILD/files/share/icons/hicolor/256x256/apps/$APPID.png"
sed -i "s|^Exec=.*|Exec=minimax-code %U|; s|^Icon=.*|Icon=$APPID|" \
    "$BUILD/files/share/applications/$APPID.desktop"

# flatpak build-finish 生成 metadata（关键：build-export 要求 sandbox 已 finalize）
flatpak build-finish "$BUILD" \
    --command=minimax-code \
    --share=network \
    --share=ipc \
    --socket=x11 \
    --socket=wayland \
    --socket=pulseaudio \
    --device=all \
    --filesystem=home \
    --allow=devel

flatpak build-export --arch="$FLATARCH" "$REPO" "$BUILD" "$VERSION"

OUT="$OUTDIR/$APPID-$VERSION-$FLATARCH.flatpak"
flatpak build-bundle "$REPO" "$OUT" "$APPID" "$VERSION" \
    --runtime-repo=https://dl.flathub.org/repo/flathub.flatpakrepo

log "[$ARCH] flatpak 完成: $OUT"
ls -lh "$OUT"
