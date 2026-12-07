#!/usr/bin/env bash
# 生成 RPM 包，支持 x86_64 / aarch64。
set -euo pipefail
source "$(dirname "$0")/common.sh"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="${WORK:-$ROOT/work}"
ARCH="$(detect_arch)"
RPMARCH="$(arch_rpm "$ARCH")"
APP="${INSTALL_DIR:-$ROOT/output/linux-app-$ARCH}"
VERSION="$(cat "$APP/VERSION" 2>/dev/null || fetch_version)"
OUTDIR="${OUTDIR:-$ROOT/dist}"
RPMDIR="$WORK/rpmbuild-$ARCH"
mkdir -p "$OUTDIR"

command -v rpmbuild >/dev/null || die "缺少 rpmbuild (Ubuntu 上 apt install rpm)"

log "[$ARCH] 构建 RPM ($RPMARCH), 版本 $VERSION"
rm -rf "$RPMDIR"
mkdir -p "$RPMDIR"/{BUILD,BUILDROOT,RPMS,SOURCES,SPECS,SRPMS}

# 将应用打成 tar 作为 source
tar -czf "$RPMDIR/SOURCES/minimax-code.tar.gz" -C "$APP" --exclude=VERSION --exclude=ARCH .

cat > "$RPMDIR/SPECS/minimax-code.spec" <<EOF
Name:           minimax-code
Version:        $VERSION
Release:        1%{?dist}
Summary:        MiniMax Code - AI Coding & Work Agent
License:        Proprietary
URL:            https://www.minimaxi.com/
Source0:        minimax-code.tar.gz

%description
Linux native repackage of MiniMax Code desktop application.
Supports mainland China and global regions.

%global debug_package %{nil}
# 应用自带大量非 ELF 的预编译资源（.bare/.node 等），rpm 的 brp-strip 会误处理导致失败
%global __strip /bin/true
%global _build_id_links none
%global __debug_install_post %{nil}
%global __spec_install_post %{nil}

%install
mkdir -p %{buildroot}/opt/minimax-code
tar -xzf %{SOURCE0} -C %{buildroot}/opt/minimax-code
install -Dm644 %{buildroot}/opt/minimax-code/share/applications/minimax-code.desktop \\
    %{buildroot}/usr/share/applications/minimax-code.desktop
install -Dm644 %{buildroot}/opt/minimax-code/share/icons/minimax-code.png \\
    %{buildroot}/usr/share/icons/hicolor/256x256/apps/minimax-code.png
install -Dm755 %{buildroot}/opt/minimax-code/bin/minimax-code \\
    %{buildroot}/usr/bin/minimax-code

%files
/opt/minimax-code
/usr/share/applications/minimax-code.desktop
/usr/share/icons/hicolor/256x256/apps/minimax-code.png
/usr/bin/minimax-code

%changelog
* Mon Dec 07 2026 MiniMax Code Linux <noreply@github.com> - $VERSION-1
- Repackage for Linux
EOF

rpmbuild --define "_topdir $RPMDIR" --target "$RPMARCH" -bb "$RPMDIR/SPECS/minimax-code.spec"
cp "$RPMDIR"/RPMS/*/minimax-code-*.rpm "$OUTDIR/"
log "[$ARCH] RPM 完成"
ls -lh "$OUTDIR"/minimax-code-*.rpm
