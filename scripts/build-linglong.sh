#!/usr/bin/env bash
# 把已生成的 Linux 应用打包为如意玲珑 .uab，支持 x86_64 / aarch64。
set -euo pipefail
source "$(dirname "$0")/common.sh"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="${WORK:-$ROOT/work}"
ARCH="$(detect_arch)"
APP="${INSTALL_DIR:-$ROOT/output/linux-app-$ARCH}"
VERSION="$(cat "$APP/VERSION" 2>/dev/null || fetch_version)"
OUTDIR="${OUTDIR:-$ROOT/dist}"
mkdir -p "$OUTDIR"

command -v ll-builder >/dev/null || die "缺少 ll-builder"
[[ -x "$APP/electron" ]] || die "请先运行 build-linux-app.sh"

# 按架构与版本生成 linglong.yaml（base 版本可用 LINGLONG_BASE 覆盖）
BASE="${LINGLONG_BASE:-org.deepin.base/25.2.1}"
LLDIR="$WORK/linglong-$ARCH"
rm -rf "$LLDIR"
mkdir -p "$LLDIR"

# 复制应用与入口到工程目录
python3 - "$APP" "$LLDIR" "$ROOT" <<'PY'
import os, shutil, sys
app, lldir, root = sys.argv[1], sys.argv[2], sys.argv[3]
shutil.copytree(app, f"{lldir}/linux-app", dirs_exist_ok=True, symlinks=True)
shutil.copy2(f"{root}/launcher/minimax-code.desktop", f"{lldir}/minimax-code.desktop")
shutil.copy2(f"{root}/assets/minimax-code.png", f"{lldir}/minimax-code.png")
p = f"{lldir}/minimax-code.desktop"
s = open(p, encoding="utf-8").read().replace("@BIN@", "/opt/minimax-code/bin/minimax-code")
open(p, "w", encoding="utf-8").write(s)
PY

cat > "$LLDIR/linglong.yaml" <<EOF
version: "1"

package:
  id: com.minimax.Code
  name: MiniMax Code
  version: ${VERSION}.1
  kind: app
  description: |
    MiniMax Code - AI 编程与工作助手（Linux 原生版）

command:
  - /opt/apps/com.minimax.Code/files/bin/minimax-code

base: $BASE

source:
  kind: local

build: |
  set -e
  APP="\$PREFIX"
  mkdir -p "\$APP/bin" "\$APP/share/icons" "\$APP/share/applications" "\$APP/files"
  cp -a /project/linux-app/. "\$APP/"
  chmod +x "\$APP/electron" 2>/dev/null || true
  chmod +x "\$APP/bin/minimax-code" 2>/dev/null || true
  cp -a "\$APP/bin" "\$APP/files/" 2>/dev/null || true
  install -Dm644 /project/minimax-code.desktop "\$APP/share/applications/minimax-code.desktop" 2>/dev/null || \\
      cp /project/minimax-code.desktop "\$APP/share/applications/"
  install -Dm644 /project/minimax-code.png "\$APP/share/icons/minimax-code.png" 2>/dev/null || \\
      cp /project/minimax-code.png "\$APP/share/icons/"
EOF

log "[$ARCH] 构建玲珑包 (base=$BASE)"
cd "$LLDIR"

# ll-builder 可能偶发基础层拉取失败，重试 3 次
for i in 1 2 3; do
    log "[$ARCH] 构建尝试 $i/3"
    if ll-builder build -f linglong.yaml; then
        break
    fi
    [[ $i -eq 3 ]] && die "[$ARCH] 玲珑构建失败（已重试 3 次）"
    sleep 5
done

UAB="$OUTDIR/com.minimax.Code_${VERSION}.1_${ARCH}.uab"
log "[$ARCH] 导出 UAB: $UAB"
ll-builder export -f linglong.yaml -o "$UAB"
log "[$ARCH] 玲珑包完成"
