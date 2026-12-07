(function () {
    // 在 Linux 无边框主窗口右上角注入最小化/最大化/关闭按钮。
    // 通过 preload 暴露的 window.electronAPI 调用原生窗口 IPC。
    var ID = "minimax-linux-window-controls";
    if (document.getElementById(ID)) return;

    var api = window.electronAPI || window.electron || null;
    if (!api) return;

    var bar = document.createElement("div");
    bar.id = ID;
    Object.assign(bar.style, {
        position: "fixed",
        top: "0",
        right: "4px",
        height: "40px",
        display: "flex",
        alignItems: "center",
        gap: "2px",
        zIndex: "2147483647",
        WebkitAppRegion: "no-drag"
    });

    function make(label, fn) {
        var b = document.createElement("button");
        b.textContent = label;
        Object.assign(b.style, {
            width: "34px",
            height: "30px",
            border: "0",
            background: "transparent",
            color: "inherit",
            fontSize: "14px",
            cursor: "pointer",
            borderRadius: "4px"
        });
        b.addEventListener("click", fn);
        bar.appendChild(b);
    }

    make("−", function () { api.windowMinimize && api.windowMinimize(); });
    make("□", function () {
        if (api.isMaximized && api.isMaximized()) {
            api.windowRestore && api.windowRestore();
        } else {
            api.windowMaximize && api.windowMaximize();
        }
    });
    make("×", function () { api.windowClose && api.windowClose(); });

    (document.body || document.documentElement).appendChild(bar);
})();
