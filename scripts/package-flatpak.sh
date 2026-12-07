#!/usr/bin/env bash
# 生成 Flatpak 单文件包（.flatpak），支持 x86_64 / aarch64。
# 使用 flathub 的 freedesktop 运行时，把已构建的 Linux 应用目录打包进去。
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

# 准备 flathub 仓库与运行时
flatpak remote-add --if-not-exists --user flathub \
    https://dl.flathub.org/repo/flathub.flatpakrepo 2>/dev/null || true
# 拉取运行时（构建需要 Platform，打包需要 runtime ref）
flatpak install --user -y flathub "org.freedesktop.Platform/$FLATARCH/$RUNTIME_VER" >/dev/null 2>&1 || \
    log "运行时安装可能已存在或失败，继续"

rm -rf "$REPO" "$BUILD"
mkdir -p "$REPO" "$BUILD/files"

# 把应用装进 flatpak 的 /app 前缀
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

# flatpak 标准目录：bin、applications、icons
mkdir -p "$BUILD/files/bin" "$BUILD/files/share/applications" \
          "$BUILD/files/share/icons/hicolor/256x256/apps"
install -Dm755 "$ROOT/launcher/minimax-code" "$BUILD/files/bin/minimax-code"
install -Dm644 "$ROOT/launcher/minimax-code.desktop" \
    "$BUILD/files/share/applications/$APPID.desktop"
install -Dm644 "$ROOT/assets/minimax-code.png" \
    "$BUILD/files/share/icons/hicolor/256x256/apps/$APPID.png"
# desktop 里的 Exec 指向 flatpak bin
sed -i "s|@BIN@|/app/bin/minimax-code|g; s|^Exec=.*|Exec=minimax-code %U|" \
    "$BUILD/files/share/applications/$APPID.desktop"

# metadata
cat > "$BUILD/metadata" <<EOF
[Application]
name=$APPID
runtime=org.freedesktop.Platform/$FLATARCH/$RUNTIME_VER
sdk=org.freedesktop.Sdk/$FLATARCH/$RUNTIME_VER
command=minimax-code

[Context]
shared=network;ipc;
sockets=x11;wayland;pulseaudio;session-bus;system-bus;
devices=all;
filesystems=home;~/.config:rw;~/.local/share:rw;
allow=devel;
EOF

# 导出为仓库并提交
flatpak build-export --arch="$FLATARCH" "$REPO" "$BUILD" "$VERSION"

# 导出单文件 bundle
OUT="$OUTDIR/$APPID-$VERSION-$FLATARCH.flatpak"
flatpak build-bundle "$REPO" "$OUT" "$APPID" "$VERSION" --runtime-repo=https://dl.flathub.org/repo/flathub.flatpakrepo

log "[$ARCH] flatpak 完成: $OUT"
ls -lh "$OUT"
