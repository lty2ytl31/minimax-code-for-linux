"use strict";
// Linux 无边框窗口的圆角实现：用 BrowserWindow.setShape 画圆角矩形，最大化时清除。
Object.defineProperty(exports, "__esModule", { value: true });
exports.applyRoundedWindowShape = applyRoundedWindowShape;

const RADIUS = 12;

function applyRoundedWindowShape(window) {
    if (process.platform !== 'linux' || !window || window.isDestroyed()) return;

    const update = () => {
        if (window.isDestroyed()) return;
        try {
            if (window.isMaximized() || window.isFullScreen()) {
                window.setShape([]);
                return;
            }
            const [w, h] = window.getSize();
            if (!w || !h) return;
            const points = [];
            const r = Math.min(RADIUS, Math.floor(Math.min(w, h) / 2));
            const step = Math.max(1, Math.ceil(r / 6));
            const arc = (cx, cy, from, to) => {
                for (let a = from; a <= to; a += Math.PI / (2 * step)) {
                    points.push({ x: Math.round(cx + r * Math.cos(a)), y: Math.round(cy + r * Math.sin(a)) });
                }
            };
            arc(r, r, Math.PI, Math.PI * 1.5);
            arc(w - r, r, Math.PI * 1.5, Math.PI * 2);
            arc(w - r, h - r, 0, Math.PI * 0.5);
            arc(r, h - r, Math.PI * 0.5, Math.PI);
            window.setShape(points);
        } catch {
            // 某些发行版/WM 不支持 setShape，忽略即可
        }
    };

    window.once('ready-to-show', update);
    window.on('resize', update);
    window.on('maximize', update);
    window.on('unmaximize', update);
    window.on('enter-full-screen', update);
    window.on('leave-full-screen', update);
    update();
}
