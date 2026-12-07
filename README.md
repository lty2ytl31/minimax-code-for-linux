# MiniMax Code for Linux

把 [MiniMax Code](https://www.minimaxi.com/) 官方 **Windows** 安装包自动重打包为 **Linux 原生应用**，并产出多种 Linux 包格式。

- **不使用 Wine**：解出官方 Electron 应用，替换 Linux Electron 运行时，重编译原生模块。
- **触发即取最新版**：每次触发 GitHub Actions 都实时读取官方 `latest.yml` 获取最新版本并构建发布（也可手动指定版本覆盖）。
- **双架构**：`x86_64` 与 `aarch64` 均使用官网对应架构的安装包与原生 runner 构建。
- **多格式**：`.deb` / `.rpm` / `.pkg.tar.zst` / `.uab`（如意玲珑）。

## 产物

| 格式 | 适用发行版 | 架构 |
| --- | --- | --- |
| `minimax-code_<版本>_amd64.deb` | Debian / Ubuntu / deepin / UOS | x86_64 |
| `minimax-code_<版本>_arm64.deb` | 同上（ARM） | aarch64 |
| `minimax-code-<版本>-1.x86_64.rpm` | Fedora / RHEL / openSUSE | x86_64 |
| `minimax-code-<版本>-1.aarch64.rpm` | 同上（ARM） | aarch64 |
| `minimax-code-<版本>-1-x86_64.pkg.tar.zst` | Arch / Manjaro | x86_64 |
| `minimax-code-<版本>-1-aarch64.pkg.tar.zst` | 同上（ARM） | aarch64 |
| `com.minimax.Code-<版本>-x86_64.flatpak` | Flatpak 通用 | x86_64 |
| `com.minimax.Code-<版本>-aarch64.flatpak` | Flatpak 通用 | aarch64 |
| `com.minimax.Code_<版本>.1_x86_64.uab` | 如意玲珑 (Linyaps) | x86_64 |
| `com.minimax.Code_<版本>.1_aarch64.uab` | 如意玲珑 (Linyaps) | aarch64 |

每个 Release 附带 `SHA256SUMS`。

## 安装

从 [Releases](../../releases) 下载对应架构的包：

```bash
# Debian / Ubuntu / deepin / UOS
sudo apt install ./minimax-code_3.1.24_amd64.deb

# Fedora / RHEL
sudo dnf install ./minimax-code-3.1.24-1.x86_64.rpm

# Arch / Manjaro
sudo pacman -U ./minimax-code-3.1.24-1-x86_64.pkg.tar.zst

# Flatpak
flatpak install ./com.minimax.Code-3.1.24-x86_64.flatpak
flatpak run com.minimax.Code

# 如意玲珑
ll-cli install ./com.minimax.Code_3.1.24.1_x86_64.uab
ll-cli run com.minimax.Code
```

安装后从应用菜单启动 “MiniMax Code”，或终端执行 `minimax-code`。

## 工作原理

1. 读取官方 `latest.yml`，拿到最新 Windows 安装包（x64 / arm64）与版本号。
2. 用静态 7-Zip 解出 NSIS 内的 `app-64.7z` / `app-arm64.7z`，取出 `app.asar`。
3. 解包 asar，应用本仓库 `patches/` 与 `scripts/linuxify.py` 的 Linux 适配补丁。
4. 安装对应架构的 Linux Electron 运行时，重编译 `better-sqlite3`、`node-pty` 等原生模块。
5. 重新打包 asar，组装完整 Linux 应用目录（含双区域 `cn` / `global` 资源）。
6. 分别调用 `dpkg-deb` / `rpmbuild` / `zstd` / `flatpak build-bundle` / `ll-builder` 产出各格式包。
7. 汇总所有架构产物，创建 GitHub Release。

### Linux 适配内容

- 无边框窗口 + `BrowserWindow.setShape` 圆角（最大化自动取消）。
- 复用内置 Windows 风格标题栏，注入最小化/最大化/关闭按钮。
- 托盘精简为「打开 / 退出」；开机自启改为 XDG autostart。
- 终端渲染器切换 DOM，解决分数缩放模糊。
- 国内 / 国际双区域切换（登录页按钮 + IPC + 启动器软链接）。
- 原生模块替换为 Linux 版并按 Electron ABI 重编译。

## 本地构建

前置依赖：`curl node npm python3 7z/7zz gcc g++ make dpkg-deb rpmbuild zstd ll-builder`。

```bash
# x86_64
bash scripts/install-native.sh
bash scripts/build-linux-app.sh
bash scripts/package-deb.sh
bash scripts/package-rpm.sh
bash scripts/package-pacman.sh
bash scripts/package-flatpak.sh
bash scripts/build-linglong.sh

# aarch64：在非 x86 机器上设置 ARCH=aarch64 重复上述命令
ARCH=aarch64 bash scripts/install-native.sh
# ...
```

## GitHub Actions

`.github/workflows/build.yml`：

- **触发即取最新版**：每次触发（推送 `v*` 标签或手动 Run workflow）都实时读取官网 `latest.yml` 获取最新版本，不再依赖定时任务。手动触发可指定版本覆盖，或勾选强制重建。
- 目标版本若已发布且未强制，则跳过；否则用矩阵并行构建两个架构。
- `x86_64` 用 `ubuntu-latest`，`aarch64` 用 GitHub 免费提供的 `ubuntu-24.04-arm` 原生 runner（无需 QEMU 交叉编译）。
- 如意玲珑包构建设置了 `continue-on-error`，基础层拉取偶发失败不会阻断其它包格式。

## 说明

本仓库仅用于在 Linux 上运行官方客户端；官方安装包、应用资源与商标归 MiniMax 所有。
