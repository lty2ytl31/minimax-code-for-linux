#!/usr/bin/env bash
# 安装目标架构的 Electron 运行时与原生模块。
# 在 x86_64 或 aarch64 原生 runner 上运行，npm 自动选择正确的架构。
set -euo pipefail
source "$(dirname "$0")/common.sh"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="${WORK:-$ROOT/work}"
ARCH="$(detect_arch)"
ELECTRON_VERSION="${ELECTRON_VERSION:-42.11.16}"

NATIVE="$WORK/native-$ARCH"
export ELECTRON_MIRROR="${ELECTRON_MIRROR:-https://npmmirror.com/mirrors/electron/}"
export npm_config_cache="${npm_config_cache:-$WORK/.npm-cache-$ARCH}"
mkdir -p "$NATIVE" "$npm_config_cache"
cd "$NATIVE"
[[ -f package.json ]] || npm init -y >/dev/null

case "$ARCH" in
    x86_64)
        NATIVE_PKGS=(
            "@vscode/ripgrep-linux-x64@1.18.0"
            "@esbuild/linux-x64@0.25.12"
            "@mariozechner/clipboard-linux-x64-gnu@0.3.9"
            "@napi-rs/keyring-linux-x64-gnu@2.1.1"
            "@ubjs/node-linux-x64-gnu@0.31.0-3"
            "@trycua/cua-driver-linux-x64-gnu@0.47.9"
        )
        ;;
    aarch64)
        NATIVE_PKGS=(
            "@vscode/ripgrep-linux-arm64@1.18.0"
            "@esbuild/linux-arm64@0.25.12"
            "@mariozechner/clipboard-linux-arm64-gnu@0.3.9"
            "@napi-rs/keyring-linux-arm64-gnu@2.1.1"
            "@ubjs/node-linux-arm64-gnu@0.31.0-3"
            "@trycua/cua-driver-linux-arm64-gnu@0.47.9"
        )
        ;;
esac

# 若 node-gyp 默认缓存不可写，可指定 NODE_HEADERS_DIR
NODEDIR_ARG=()
if [[ -n "${NODE_HEADERS_DIR:-}" && -d "$NODE_HEADERS_DIR" ]]; then
    NODEDIR_ARG=(--nodedir="$NODE_HEADERS_DIR")
fi

log "[$ARCH] 安装 Electron $ELECTRON_VERSION 与原生模块"
npm install --no-save "${NODEDIR_ARG[@]}" \
    "electron@$ELECTRON_VERSION" \
    @electron/rebuild \
    better-sqlite3@12.11.1 \
    node-pty@1.1.0 \
    "${NATIVE_PKGS[@]}"

# 某些环境 electron 二进制下载脚本被跳过，手动补齐
if [[ ! -d node_modules/electron/dist ]]; then
    log "[$ARCH] Electron 二进制缺失，手动下载"
    [[ "$ARCH" == "aarch64" ]] && ARCHNAME="arm64" || ARCHNAME="x64"
    ZIP="electron-v${ELECTRON_VERSION}-linux-${ARCHNAME}.zip"
    curl -fL --retry 3 --max-time 600 -o "$WORK/$ZIP" \
        "https://cdn.npmmirror.com/binaries/electron/${ELECTRON_VERSION}/${ZIP}"
    mkdir -p node_modules/electron/dist
    python3 - "$WORK/$ZIP" "node_modules/electron/dist" <<'PY'
import zipfile, sys
zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])
open(f"{sys.argv[2]}/../path.txt", "w").write("dist/electron")
PY
    chmod +x node_modules/electron/dist/electron node_modules/electron/dist/chrome-sandbox 2>/dev/null || true
fi

# 声明依赖以便 electron-rebuild 识别
python3 - <<'PY'
import json
p='package.json'; d=json.load(open(p))
d['dependencies']={'better-sqlite3':'12.11.1','node-pty':'1.1.0','electron':'42.11.16'}
json.dump(d,open(p,'w'),indent=2)
PY

log "[$ARCH] 按 Electron ABI 重编译原生模块"
export XDG_CACHE_HOME="${XDG_CACHE_HOME:-$WORK/.cache-$ARCH}"
./node_modules/.bin/electron-rebuild -v "$ELECTRON_VERSION" -f -m . \
    -e node_modules/electron/dist -o better-sqlite3,node-pty 2>&1 || true

[[ -d node_modules/electron/dist ]] || die "[$ARCH] Electron 运行时缺失"
log "[$ARCH] 原生依赖就绪: $NATIVE"
