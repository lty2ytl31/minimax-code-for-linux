#!/usr/bin/env bash
# 公共变量与函数：架构映射、官网版本探测、下载。
set -euo pipefail

CDN_BASE="https://filecdn.minimax.chat/public/minimax-agent-prod/release"
LATEST_YML="$CDN_BASE/latest.yml"

log() { printf '\033[1;32m==>\033[0m %s\n' "$*"; }
die() { echo "错误: $*" >&2; exit 1; }

# 目标架构：x86_64 或 aarch64，由 ARCH 环境变量覆盖
detect_arch() {
    local raw="${ARCH:-$(uname -m)}"
    case "$raw" in
        x86_64|amd64)  echo "x86_64" ;;
        aarch64|arm64) echo "aarch64" ;;
        *) die "不支持的架构: $raw (仅支持 x86_64 / aarch64)" ;;
    esac
}

# 架构 → 官网安装包后缀
arch_exe_suffix() {
    case "$1" in
        x86_64)  echo "x64" ;;
        aarch64) echo "arm64" ;;
        *) die "不支持的架构: $1" ;;
    esac
}

# 架构 → 官网安装包内部 7z 名
arch_inner_7z() {
    case "$1" in
        x86_64)  echo "app-64.7z" ;;
        aarch64) echo "app-arm64.7z" ;;
        *) die "不支持的架构: $1" ;;
    esac
}

# 架构 → Debian 架构名
arch_deb() {
    case "$1" in
        x86_64)  echo "amd64" ;;
        aarch64) echo "arm64" ;;
        *) die "不支持的架构: $1" ;;
    esac
}

# 架构 → RPM 架构名
arch_rpm() {
    case "$1" in
        x86_64)  echo "x86_64" ;;
        aarch64) echo "aarch64" ;;
        *) die "不支持的架构: $1" ;;
    esac
}

# 架构 → pacman 架构名
arch_pacman() {
    case "$1" in
        x86_64)  echo "x86_64" ;;
        aarch64) echo "aarch64" ;;
        *) die "不支持的架构: $1" ;;
    esac
}

# 从 official latest.yml 获取最新版本号
fetch_version() {
    if [[ -n "${VERSION:-}" ]]; then echo "$VERSION"; return; fi
    local yml
    yml="$(curl -fsSL --max-time 30 "$LATEST_YML")" || die "获取官网版本信息失败"
    echo "$yml" | sed -nE 's/^version: *"?([0-9][^ "]+)"?.*/\1/p' | head -1
}

# 下载对应架构的官方安装包，路径由第一个参数指定
download_installer() {
    local version="$1" arch="$2" dest="$3"
    local suffix; suffix="$(arch_exe_suffix "$arch")"
    local url="$CDN_BASE/MiniMax%20Code%20Setup%20${version}-${suffix}.exe"
    if [[ -f "$dest" ]]; then
        log "使用已缓存安装包: $dest"
        return
    fi
    log "从官网下载 $arch 安装包: $url"
    curl -fL --retry 3 --max-time 900 -o "$dest" "$url"
}
