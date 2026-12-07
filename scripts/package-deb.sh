#!/usr/bin/env bash
# 生成 Debian .deb 包，支持 amd64 / arm64。
set -euo pipefail
source "$(dirname "$0")/common.sh"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="${WORK:-$ROOT/work}"
ARCH="$(detect_arch)"
VERSION="$(cat "${INSTALL_DIR:-$WORK/output/linux-app-$ARCH}/VERSION" 2>/dev/null || fetch_version)"
DEBARCH="$(arch_deb "$ARCH")"
APP="${INSTALL_DIR:-$ROOT/output/linux-app-$ARCH}"
OUTDIR="${OUTDIR:-$ROOT/dist}"
PKG="$WORK/deb-$ARCH"
mkdir -p "$OUTDIR"

log "[$ARCH] 构建 deb ($DEBARCH), 版本 $VERSION"
rm -rf "$PKG"
mkdir -p "$PKG/DEBIAN"
cat > "$PKG/DEBIAN/control" <<EOF
Package: minimax-code
Version: $VERSION
Section: devel
Priority: optional
Architecture: $DEBARCH
Maintainer: MiniMax Code Linux <noreply@github.com>
Homepage: https://www.minimaxi.com/
Description: MiniMax Code - AI Coding & Work Agent
 Linux native repackage of MiniMax Code desktop application.
 Supports mainland China and global regions.
EOF

mkdir -p "$PKG/opt/minimax-code"
python3 - "$APP" "$PKG/opt/minimax-code" <<'PY'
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
PY

install -Dm644 "$APP/share/applications/minimax-code.desktop" \
    "$PKG/usr/share/applications/minimax-code.desktop"
install -Dm644 "$ROOT/assets/minimax-code.png" \
    "$PKG/usr/share/icons/hicolor/256x256/apps/minimax-code.png"
install -Dm755 "$ROOT/launcher/minimax-code" \
    "$PKG/usr/bin/minimax-code"
# 系统安装时让启动器指向 /opt 路径
sed -i 's|MINIMAX_CODE_ROOT:-/opt/minimax-code|MINIMAX_CODE_ROOT:-/opt/minimax-code|' "$PKG/usr/bin/minimax-code"

dpkg-deb --root-owner-group --build "$PKG" "$OUTDIR/minimax-code_${VERSION}_${DEBARCH}.deb"
log "[$ARCH] deb 完成: $OUTDIR/minimax-code_${VERSION}_${DEBARCH}.deb"
