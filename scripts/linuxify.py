#!/usr/bin/env python3
"""为 MiniMax Code 3.1.24 的 app.asar 解包目录应用 Linux 原生适配。

这是本项目自己编写的补丁脚本：直接读取官方 app.asar 解包后的 JS/HTML，
按锚点做幂等修改，不依赖任何第三方重打包项目。

用法:
    python3 scripts/linuxify.py --app <解包目录> --region cn|global
"""
import argparse
import json
import re
import shutil
from pathlib import Path

PATCHES = Path(__file__).resolve().parent.parent / "patches"


def read(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def write(path: Path, text: str) -> None:
    path.write_text(text, encoding="utf-8")


def replace_once(text: str, old: str, new: str, path: Path, *, optional: bool = False) -> str:
    if old in text:
        return text.replace(old, new, 1)
    if optional:
        return text
    raise SystemExit(f"[linuxify] 找不到锚点: {path} :: {old[:80]!r}")


# ---------------------------------------------------------------------------
# 1. 窗口：Linux 下使用无边框窗口 + 自定义标题栏
# ---------------------------------------------------------------------------
def patch_login_window(app: Path) -> None:
    p = app / "dist/main/windows/loginWindow.js"
    s = read(p)
    if "frame: process.platform !== 'linux'" in s:
        return
    anchor = "titleBarStyle: (0, utils_2.getTitleBarStyle)(process.platform),"
    s = replace_once(s, anchor, anchor + "\n        frame: process.platform !== 'linux',", p)
    write(p, s)


def patch_archon_window(app: Path) -> None:
    p = app / "dist/main/windows/archonChatWindow.js"
    s = read(p)
    if "frame: process.platform !== 'linux'" not in s:
        anchor = "titleBarStyle: process.platform === 'win32' ? 'hidden' : (0, utils_2.getTitleBarStyle)(process.platform),"
        s = replace_once(s, anchor, anchor + "\n        frame: process.platform !== 'linux',", p)
    # Linux 也复用应用内置的 Windows 风格标题栏布局
    s = replace_once(
        s,
        "...(process.platform === 'win32'\n            ? {",
        "...(process.platform === 'win32' || process.platform === 'linux'\n            ? {",
        p,
        optional=True,
    )
    if "installWindowsTitlebar)(window);" in s and "(0, windows_titlebar_1.installWindowsTitlebar)(window);" in s:
        pass
    write(p, s)


def patch_windows_titlebar(app: Path) -> None:
    """让应用内置标题栏在 Linux 下也生效（原逻辑只允许 win32）。"""
    p = app / "dist/main/windows/windows-titlebar.js"
    s = read(p)
    s = replace_once(
        s,
        "if (process.platform !== 'win32')\n        return;",
        "if (process.platform !== 'win32' && process.platform !== 'linux')\n        return;",
        p,
        optional=True,
    )
    write(p, s)


def patch_preload_titlebar(app: Path) -> None:
    p = app / "dist/main/preload.js"
    s = read(p)
    old = "...(process.platform === 'win32' && desktopWindowKind === 'main'"
    new = "...((process.platform === 'win32' || process.platform === 'linux') && desktopWindowKind === 'main'"
    s = replace_once(s, old, new, p, optional=True)
    write(p, s)


# ---------------------------------------------------------------------------
# 2. 圆角窗口：Linux 下用 BrowserWindow.setShape 实现圆角
# ---------------------------------------------------------------------------
def patch_rounded_shape(app: Path) -> None:
    target = app / "dist/main/windows/rounded-shape.js"
    write(target, (PATCHES / "rounded-shape.js").read_text(encoding="utf-8"))

    for rel in ("dist/main/windows/loginWindow.js", "dist/main/windows/archonChatWindow.js"):
        p = app / rel
        s = read(p)
        if 'require("./rounded-shape")' not in s:
            anchor = 'const utils_2 = require("./utils");'
            s = replace_once(s, anchor, anchor + '\nconst rounded_shape_1 = require("./rounded-shape");', p)
        if "applyRoundedWindowShape" not in s:
            anchor = "context.setWindow(window);"
            s = replace_once(s, anchor, anchor + "\n    (0, rounded_shape_1.applyRoundedWindowShape)(window);", p)
        write(p, s)


# ---------------------------------------------------------------------------
# 3. 菜单：登录页无菜单栏；帮助菜单去掉 Windows 专属的“检查更新”
# ---------------------------------------------------------------------------
def patch_menu(app: Path) -> None:
    p = app / "dist/main/modules/menu/index.js"
    s = read(p)
    marker = "function setupLoginMenu() {"
    if marker not in s:
        raise SystemExit(f"[linuxify] 找不到 setupLoginMenu: {p}")
    head, tail = s.split(marker, 1)
    if "Menu.setApplicationMenu(null);" not in tail[:400]:
        tail = "\n    electron_1.Menu.setApplicationMenu(null);\n    return;" + tail
    s = head + marker + tail

    help_marker = "function buildHelpSubmenu(isEn, onCheckForUpdates, onOpenFeedback) {"
    if help_marker in s and "onCheckForUpdates = null;" not in s:
        s = replace_once(s, help_marker, help_marker + "\n    onCheckForUpdates = null;", p)
    write(p, s)


# ---------------------------------------------------------------------------
# 4. 托盘：Linux 只保留“打开”与“退出”
# ---------------------------------------------------------------------------
def patch_tray(app: Path) -> None:
    p = app / "dist/main/modules/tray/index.js"
    s = read(p)
    if "label: '打开'" not in s:
        marker = "function createContextMenu() {"
        if marker not in s:
            raise SystemExit(f"[linuxify] 找不到 createContextMenu: {p}")
        block = """
    if (process.platform === 'linux') {
        return electron_1.Menu.buildFromTemplate([
            { label: '打开', click: () => { const w = manager_1.windowManager.getWindow(); if (w && !w.isDestroyed()) { w.show(); w.focus(); } } },
            { type: 'separator' },
            { label: '退出', click: () => { if (trayQuitHandler) { trayQuitHandler(); return; } electron_1.app.quit(); } },
        ]);
    }
"""
        s = replace_once(s, marker, marker + block, p)
    write(p, s)


# ---------------------------------------------------------------------------
# 5. 开机自启：Electron 在 Linux 上 setLoginItemSettings 无效，改为 XDG autostart
# ---------------------------------------------------------------------------
def patch_autostart(app: Path) -> None:
    p = app / "dist/main/ipc/settings.ipc.js"
    s = read(p)
    if "linuxAutostartFile" in s:
        return
    if 'require("node:fs")' not in s:
        anchor = 'const node_util_1 = require("node:util");'
        if anchor in s:
            s = replace_once(s, anchor, anchor + '\nconst fs = require("node:fs");', p)
        else:
            s = 'const fs = require("node:fs");\n' + s

    start = s.find("function setLoginItemSettings(enabled) {")
    end = s.find("const openSystemNotificationSettings", start)
    if start == -1 or end == -1:
        raise SystemExit(f"[linuxify] 找不到自启动函数: {p}")
    replacement = '''function linuxAutostartFile() {
    return path_1.default.join(os_1.default.homedir(), '.config', 'autostart', 'minimax-code.desktop');
}
function setLoginItemSettings(enabled) {
    if (process.platform === 'linux') {
        const file = linuxAutostartFile();
        if (enabled && electron_1.app.isPackaged) {
            fs.mkdirSync(path_1.default.dirname(file), { recursive: true });
            const launcher = process.env.MINIMAX_CODE_LAUNCHER ||
                '/usr/share/linglong/entries/applications/minimax-code.desktop';
            fs.writeFileSync(file, `[Desktop Entry]
Type=Application
Name=MiniMax Code
Comment=AI Coding & Work Agent
Exec=${launcher}
Terminal=false
X-GNOME-Autostart-enabled=true
`);
        } else {
            try { fs.rmSync(file, { force: true }); } catch { /* ignore */ }
        }
        return;
    }
    electron_1.app.setLoginItemSettings({ openAtLogin: electron_1.app.isPackaged && enabled, openAsHidden: false });
}
function getLoginItemSettings() {
    if (process.platform === 'linux') return fs.existsSync(linuxAutostartFile());
    if (!electron_1.app.isPackaged) return false;
    const settings = electron_1.app.getLoginItemSettings();
    return settings.openAtLogin;
}
'''
    s = s[:start] + replacement + s[end:]
    write(p, s)


# ---------------------------------------------------------------------------
# 6. 终端渲染器：分数缩放下 Canvas 文字模糊，改为 DOM 渲染
# ---------------------------------------------------------------------------
def patch_terminal_renderer(app: Path) -> None:
    marker = "let i=function(e,t){try{let n=new d.WebglAddon"
    for p in (app / "out/_next/static/chunks").glob("*.js"):
        s = read(p)
        start = s.find(marker)
        if start == -1:
            continue
        end = s.find("}(t,e=>en(e));", start)
        if end == -1:
            continue
        end += len("}(t,e=>en(e));")
        s = s[:start] + 'let i=(en("dom"),null);' + s[end:]
        write(p, s)
        print(f"[linuxify] 终端渲染器 -> DOM: {p.name}")


# ---------------------------------------------------------------------------
# 7. 区域切换：国内 / 国际双区域，登录页按钮 + IPC + 资源软链接
# ---------------------------------------------------------------------------
def patch_region_switch(app: Path, region: str) -> None:
    target = app / "dist/main/modules/menu/region-switch.js"
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(PATCHES / "region-switch.js", target)

    main = app / "dist/main/index.js"
    s = read(main)
    if 'require("./modules/menu/region-switch");' not in s:
        anchor = 'require("./sigtrap-guard");'
        s = replace_once(s, anchor, anchor + '\nrequire("./modules/menu/region-switch");', main)
        write(main, s)

    preload = app / "dist/main/preload.js"
    s = read(preload)
    if "minimaxRegionAPI" not in s:
        anchor = "electron_1.contextBridge.exposeInMainWorld('electronObservability', electronObservability);"
        addition = (
            anchor
            + "\nelectron_1.contextBridge.exposeInMainWorld('minimaxRegionAPI', {\n"
            + "    switchTo: (region) => electron_1.ipcRenderer.invoke('minimax:switch-region', region),\n"
            + "    current: () => electron_1.ipcRenderer.invoke('minimax:current-region'),\n"
            + "});"
        )
        s = replace_once(s, anchor, addition, preload)
        write(preload, s)

    login = app / "out/login/index.html"
    s = read(login)
    label = "切换国际" if region == "cn" else "切换国内"
    target_region = "global" if region == "cn" else "cn"
    js = (PATCHES / "login-region-switch.js").read_text(encoding="utf-8")
    js = js.replace("__REGION__", region).replace("__LABEL__", label).replace("__TARGET__", target_region)
    block = "<script>" + js + "</script>"
    start = s.find("<script>(function(){\nvar REGION=")
    if start != -1:
        end = s.find("</script>", start)
        s = s[:start] + block + s[end + len("</script>"):]
    else:
        s = replace_once(s, "</body>", block + "</body>", login)
    write(login, s)


# ---------------------------------------------------------------------------
# 8. 主界面：在内置标题栏右侧加入最小化/最大化/关闭按钮
# ---------------------------------------------------------------------------
def patch_archon_controls(app: Path) -> None:
    p = app / "out/archon/index.html"
    s = read(p)
    js = (PATCHES / "archon-window-controls.js").read_text(encoding="utf-8")
    block = '<script id="minimax-archon-patch">' + js + "</script>"
    start = s.find('<script id="minimax-archon-patch">')
    if start != -1:
        end = s.find("</script>", start)
        s = s[:start] + block + s[end + len("</script>"):]
    else:
        s = replace_once(s, "</body>", block + "</body>", p)
    write(p, s)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--app", required=True, type=Path)
    ap.add_argument("--region", required=True, choices=["cn", "global"])
    args = ap.parse_args()
    app = args.app.resolve()
    if not (app / "dist/main").is_dir():
        raise SystemExit(f"[linuxify] 无效的 app 目录: {app}")

    patch_login_window(app)
    patch_archon_window(app)
    patch_windows_titlebar(app)
    patch_preload_titlebar(app)
    patch_terminal_renderer(app)
    patch_rounded_shape(app)
    patch_menu(app)
    patch_tray(app)
    patch_autostart(app)
    patch_region_switch(app, args.region)
    patch_archon_controls(app)
    print(f"[linuxify] 已应用全部 Linux 适配补丁: {app} ({args.region})")


if __name__ == "__main__":
    main()
