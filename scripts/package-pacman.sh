#!/usr/bin/env bash
# 生成 Arch Linux .pkg.tar.zst 包，支持 x86_64 / aarch64。
set -euo pipefail
source "$(dirname "$0")/common.sh"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="${WORK:-$ROOT/work}"
ARCH="$(detect_arch)"
PACARCH="$(arch_pacman "$ARCH")"
APP="${INSTALL_DIR:-$ROOT/output/linux-app-$ARCH}"
VERSION="$(cat "$APP/VERSION" 2>/dev/null || fetch_version)"
OUTDIR="${OUTDIR:-$ROOT/dist}"
PKGDIR="$WORK/pacman-$ARCH"
mkdir -p "$OUTDIR"

command -v makepkg >/dev/null || die "缺少 makepkg (Arch 上 pacman -S base-devel)"

log "[$ARCH] 构建 pacman 包 ($PACARCH), 版本 $VERSION"
rm -rf "$PKGDIR"
mkdir -p "$PKGDIR/pkg/opt/minimax-code"

python3 - "$APP" "$PKGDIR/pkg/opt/minimax-code" <<'PY'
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
    "$PKGDIR/pkg/usr/share/applications/minimax-code.desktop"
install -Dm644 "$ROOT/assets/minimax-code.png" \
    "$PKGDIR/pkg/usr/share/icons/hicolor/256x256/apps/minimax-code.png"
install -Dm755 "$ROOT/launcher/minimax-code" \
    "$PKGDIR/pkg/usr/bin/minimax-code"

cat > "$PKGDIR/.PKGINFO" <<EOF
pkgname = minimax-code
pkgver = $VERSION-1
pkgdesc = MiniMax Code - AI Coding & Work Agent
url = https://www.minimaxi.com/
license = custom
arch = $PACARCH
size = $(du -sb "$PKGDIR/pkg" | cut -f1)
EOF

# 用 makepkg 打包已有 pkgdir（跳过构建）
cd "$PKGDIR"
if command -v makepkg >/dev/null; then
    cat > PKGBUILD <<EOF
pkgname=minimax-code
pkgver=$VERSION
pkgrel=1
pkgdesc="MiniMax Code - AI Coding & Work Agent"
arch=('$PACARCH')
license=('custom')
package() {
  cp -a pkg/. "\$pkgdir/"
}
EOF
    makepkg --packagelist >/dev/null 2>&1 || true
    SUDO_ASKPASS=/bin/true makepkg -f --skipinteg --nodeps --noarchive 2>/dev/null || true
fi

# 直接生成 .pkg.tar.zst（更可靠）
tar --use-compress-program=zstd -cf \
    "$OUTDIR/minimax-code-$VERSION-1-$PACARCH.pkg.tar.zst" -C "$PKGDIR/pkg" .
log "[$ARCH] pacman 包完成"
ls -lh "$OUTDIR"/*.pkg.tar.zst
