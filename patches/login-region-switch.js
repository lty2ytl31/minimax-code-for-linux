(function () {
    var REGION = "__REGION__";
    var LABEL = "__LABEL__";
    var TARGET = "__TARGET__";
    var api = null;

    function ensureButton() {
        if (document.getElementById("minimax-region-switch")) return;
        var btn = document.createElement("button");
        btn.id = "minimax-region-switch";
        btn.textContent = LABEL;
        Object.assign(btn.style, {
            position: "fixed",
            left: "12px",
            bottom: "12px",
            zIndex: "2147483647",
            padding: "6px 12px",
            fontSize: "12px",
            border: "1px solid rgba(128,128,128,.5)",
            borderRadius: "6px",
            background: "rgba(128,128,128,.12)",
            color: "inherit",
            cursor: "pointer"
        });
        btn.title = "切换后应用将自动重启";
        btn.addEventListener("click", function () {
            if (api && api.switchTo) {
                api.switchTo(TARGET);
            }
        });
        (document.body || document.documentElement).appendChild(btn);
    }

    function poll() {
        if (!api && window.minimaxRegionAPI) {
            api = window.minimaxRegionAPI;
        }
        if (document.body) ensureButton();
    }

    var timer = setInterval(function () {
        poll();
        if (api && document.getElementById("minimax-region-switch")) {
            clearInterval(timer);
        }
    }, 300);
    poll();
})();
