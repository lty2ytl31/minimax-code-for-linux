"use strict";
// 国内 / 国际区域切换：登录页按钮通过 IPC 写入区域标记并重启。
// 真正的 resources 软链接由启动器在下次启动时按标记重建
// （玲珑应用目录只读，不能在 app 进程里改软链接）。
const electron_1 = require("electron");
const fs = require("node:fs");
const path = require("node:path");

const REGION_FILE = path.join(electron_1.app.getPath('userData'), 'region');

function currentRegion() {
    try {
        const v = fs.readFileSync(REGION_FILE, 'utf8').trim();
        return v === 'global' ? 'global' : 'cn';
    } catch {
        return 'cn';
    }
}

electron_1.ipcMain.handle('minimax:current-region', async () => currentRegion());

electron_1.ipcMain.handle('minimax:switch-region', async (_event, region) => {
    const target = region === 'global' ? 'global' : 'cn';
    try {
        fs.mkdirSync(path.dirname(REGION_FILE), { recursive: true });
        fs.writeFileSync(REGION_FILE, target, 'utf8');
    } catch (err) {
        console.error('[region] 写入区域标记失败:', err);
        return false;
    }
    electron_1.app.relaunch();
    electron_1.app.exit(0);
    return true;
});
