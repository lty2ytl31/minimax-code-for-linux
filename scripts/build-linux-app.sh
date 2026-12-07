#!/usr/bin/env bash
# 从官方 MiniMax Code Windows 安装包制作 Linux 原生 Electron 应用。
# 支持 x86_64 与 aarch64，全部脚本由本项目自行编写。
set -euo pipefail
source "$(dirname "$0")/common.sh"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="${WORK:-$ROOT/work}"
ARCH="$(detect_arch)"
VERSION="$(fetch_version)"
INSTALL_DIR="${INSTALL_DIR:-$ROOT/output/linux-app-$ARCH}"
SEVENZ="${SEVENZ:-7zz}"
ASAR="$WORK/tools/node_modules/.bin/asar"

log "[$ARCH] 目标版本: $VERSION"

# 依赖检查
for t in curl node npm python3 "$SEVENZ"; do
    command -v "$t" >/dev/null 2>&1 || die "缺少依赖: $t"
done
mkdir -p "$WORK/tools" "$INSTALL_DIR"

# asar 工具
if [[ ! -x "$ASAR" ]]; then
    log "安装 @electron/asar"
    (cd "$WORK/tools" && npm init -y >/dev/null 2>&1 && npm install --no-save @electron/asar >/dev/null)
fi

# 下载并解包官方安装包
EXE="${EXE:-$WORK/MiniMax-Code-$VERSION-$ARCH.exe}"
download_installer "$VERSION" "$ARCH" "$EXE"
INNER="$(arch_inner_7z "$ARCH")"
log "[$ARCH] 解出 $INNER"
(cd "$WORK" && "$SEVENZ" e -y "$EXE" "\$PLUGINSDIR/$INNER" >/dev/null)
log "[$ARCH] 解出 app.asar"
(cd "$WORK" && "$SEVENZ" x -y "$INNER" 'resources/app.asar' -o"extracted-$ARCH" >/dev/null)
# 附带资源（resources/resources、app-update.yml）
(cd "$WORK" && "$SEVENZ" x -y "$INNER" 'resources/app-update.yml' -o"extracted-$ARCH" >/dev/null 2>&1 || true)

# 解包 asar → 打补丁 → 重新打包
for REGION in cn global; do
    APP_DIR="$WORK/app-$ARCH-$REGION"
    if [[ ! -f "$APP_DIR/package.json" ]]; then
        log "[$ARCH] 解包 app.asar ($REGION)"
        rm -rf "$APP_DIR"
        "$ASAR" extract "$WORK/extracted-$ARCH/resources/app.asar" "$APP_DIR" >/dev/null 2>&1 || true
        [[ -f "$APP_DIR/package.json" ]] || die "asar 解包失败"
    fi
    log "[$ARCH] 应用 Linux 适配补丁 ($REGION)"
    python3 "$ROOT/scripts/linuxify.py" --app "$APP_DIR" --region "$REGION"
    log "[$ARCH] 重新打包 app.asar ($REGION)"
    mkdir -p "$WORK/stage-$ARCH-$REGION/resources"
    "$ASAR" pack "$APP_DIR" "$WORK/stage-$ARCH-$REGION/resources/app.asar" --unpack-dir node_modules >/dev/null
done

# 复制 Linux Electron 运行时
NATIVE="${NATIVE:-$WORK/native-$ARCH}"
[[ -d "$NATIVE/node_modules/electron/dist" ]] || die "缺少 Linux Electron 运行时，请先运行 install-native.sh"
log "[$ARCH] 组装 Linux 应用目录"
python3 - "$NATIVE/node_modules/electron/dist" "$INSTALL_DIR" <<'PY'
import os, shutil, sys
src, dst = sys.argv[1], sys.argv[2]
os.makedirs(dst, exist_ok=True)
for name in os.listdir(src):
    s, d = os.path.join(src, name), os.path.join(dst, name)
    if os.path.isdir(s):
        shutil.copytree(s, d, dirs_exist_ok=True, symlinks=True)
    else:
        shutil.copy2(s, d, follow_symlinks=False)
        if name in ('electron', 'chrome-sandbox', 'chrome_crashpad_handler'):
            os.chmod(d, 0o755)
print('electron dist copied')
PY
rm -rf "$INSTALL_DIR/resources"

# 复制双区域资源
for REGION in cn global; do
    TARGET="$INSTALL_DIR/resources-$REGION"
    python3 - "$WORK" "$ARCH" "$REGION" "$TARGET" <<'PY'
import os, shutil, sys
work, arch, region, target = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
os.makedirs(target, exist_ok=True)
shutil.copy2(f"{work}/stage-{arch}-{region}/resources/app.asar", target)
unpacked = f"{work}/stage-{arch}-{region}/resources/app.asar.unpacked"
if os.path.isdir(unpacked):
    shutil.copytree(unpacked, os.path.join(target, "app.asar.unpacked"), dirs_exist_ok=True, symlinks=True)
res = f"{work}/extracted-{arch}/resources/resources"
if os.path.isdir(res):
    shutil.copytree(res, os.path.join(target, "resources"), dirs_exist_ok=True, symlinks=True)
upd = f"{work}/extracted-{arch}/app-update.yml"
if os.path.isfile(upd):
    shutil.copy2(upd, target)
print(f"resources-{region} ready")
PY
done
ln -sfn resources-cn "$INSTALL_DIR/resources"

# 安装启动器与桌面入口
log "[$ARCH] 安装启动器"
python3 - "$ROOT" "$INSTALL_DIR" <<'PY'
import os, shutil, sys
root, dst = sys.argv[1], sys.argv[2]
for d in ('bin', 'share/icons', 'share/applications'):
    os.makedirs(f"{dst}/{d}", exist_ok=True)
shutil.copy2(f"{root}/launcher/minimax-code", f"{dst}/bin/minimax-code")
os.chmod(f"{dst}/bin/minimax-code", 0o755)
shutil.copy2(f"{root}/assets/minimax-code.png", f"{dst}/share/icons/minimax-code.png")
tpl = open(f"{root}/launcher/minimax-code.desktop", encoding="utf-8").read()
open(f"{dst}/share/applications/minimax-code.desktop", "w", encoding="utf-8").write(
    tpl.replace("@BIN@", "/opt/minimax-code/bin/minimax-code"))
print("launcher installed")
PY

# 写版本信息供打包脚本使用
echo "$VERSION" > "$INSTALL_DIR/VERSION"
echo "$ARCH" > "$INSTALL_DIR/ARCH"

log "[$ARCH] 完成: $INSTALL_DIR"
