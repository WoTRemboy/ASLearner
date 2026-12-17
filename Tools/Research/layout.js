"use strict";

const byId = id => document.getElementById(id);
const fixture = byId("fixture");
const content = byId("content");
const consent = byId("consent");
const action = byId("action");
const cue = byId("cue");
const resize = byId("resize");
const maya = byId("maya");
let pair, settle;

function show(panel) {
    for (const id of ["setup", "session", "between", "report"]) byId(id).hidden = panel !== id;
    byId("clear").hidden = panel === "setup";
    window.scrollTo(0, 0);
}

function size() {
    return fixture.clientWidth + "x" + fixture.clientHeight;
}

function playback(on) {
    if (on) maya.src = "../../ASLearner/Resources/Maya/476-a.gif";
    else maya.removeAttribute("src");
    maya.hidden = !on;
    byId("still").hidden = on;
    byId("play").textContent = on ? "Скрыть пример" : "Показать пример";
    byId("play").setAttribute("aria-pressed", String(on));
}

function help(open) {
    byId("detail").hidden = !open;
    byId("help").setAttribute("aria-expanded", String(open));
    if (open) {
        pair.help();
        byId("detail").focus();
    } else content.scrollTop = 0;
}

function resetFlags() {
    byId("visibility").disabled = true;
    byId("hands").value = byId("reference").value = "";
    clearTimeout(settle);
}

function openTask() {
    if (pair?.phase !== "ready") return;
    fixture.classList.remove("compact");
    fixture.dataset.scale = pair.data.textSize;
    action.textContent = "Начать";
    action.classList.remove("stop");
    resize.disabled = cue.disabled = true;
    cue.textContent = "Mark stop cue";
    resetFlags();
    show("session");
    pair.open(size());
    fixture.dataset.variant = pair.trial.variant;
    byId("progress").textContent = "Trial " + pair.data.trials.length + " / 2";
    help(false);
    byId("instruction").focus({ preventScroll: true });
}

function finish(status) {
    if (!["instruction", "active"].includes(pair?.phase)) return;
    pair.finish(status, size());
    playback(false);
    resetFlags();
    if (pair.phase === "ready") {
        show("between");
        byId("next").focus();
        return;
    }
    const delta = pair.comparison();
    byId("status").textContent = pair.data.mode + " · " + pair.data.order + " · " + pair.phase;
    byId("summary").textContent = delta
        ? "B minus A. Positive values mean longer times, more help requests or more overlap in B."
        : "No comparison. The pair ended early, a preparation size changed, trial dimensions differ or playback differed.";
    byId("record").textContent = JSON.stringify({ ...pair.data, deltaBMinusA: delta }, null, 2);
    show("report");
    byId("record").focus({ preventScroll: true });
}

function clear() {
    byId("banner").hidden = true;
    if (pair?.data.mode === "participant") byId("order").value = pair.data.order === "AB" ? "BA" : "AB";
    pair = null;
    playback(false);
    resetFlags();
    byId("record").textContent = byId("status").textContent = byId("summary").textContent = "";
    consent.checked = false;
    byId("begin").disabled = true;
    show("setup");
}

function markCue() {
    if (pair?.phase !== "active" || cue.disabled) return;
    pair.cue();
    cue.textContent = "Cue marked";
    cue.disabled = true;
}

byId("detail").textContent = byId("hint").textContent;
for (const id of ["hands", "reference"]) {
    const select = byId(id);
    select.add(new Option("Unobserved", ""));
    select.add(new Option("Covered", "yes"));
    select.add(new Option("Clear", "no"));
    select.onchange = () => {
        const flag = key => ({ yes: true, no: false })[byId(key).value] ?? null;
        pair.observe(flag("hands"), flag("reference"));
    };
}

consent.onchange = () => { byId("begin").disabled = !consent.checked; };
function enter(synthetic) {
    if (pair || (!synthetic && !consent.checked)) return;
    byId("banner").hidden = !synthetic;
    pair = new LayoutPair(byId("order").value, byId("device").value, byId("scale").value, synthetic);
    openTask();
}
byId("begin").onclick = () => enter(false);
byId("dry").onclick = () => enter(true);
byId("next").onclick = openTask;
byId("help").onclick = () => help(byId("detail").hidden);
byId("play").onclick = () => {
    pair.toggleExample();
    playback(maya.hidden);
};
maya.onerror = () => finish("incomplete");
action.onclick = () => {
    if (pair.phase === "active") return finish("complete");
    pair.start(size());
    help(false);
    action.textContent = "Остановить";
    action.classList.add("stop");
    cue.disabled = resize.disabled = false;
};
resize.onclick = () => {
    fixture.classList.add("compact");
    resize.disabled = true;
};
new ResizeObserver(() => {
    if (!["instruction", "active"].includes(pair?.phase)) return;
    pair.resize(size());
    if (pair.phase !== "active") return;
    resetFlags();
    settle = setTimeout(() => {
        pair.settle(size());
        byId("visibility").disabled = !pair.trial.resized;
    }, 250);
}).observe(fixture);

cue.onclick = markCue;
document.addEventListener("keydown", event => {
    if (event.shiftKey && event.code === "KeyS" && !event.repeat) markCue();
});
byId("close").onclick = () => finish("cancelled");
byId("interrupt").onclick = () => finish("incomplete");
document.addEventListener("visibilitychange", () => {
    if (document.hidden) finish("incomplete");
});
byId("clear").onclick = clear;
window.addEventListener("pagehide", clear);
clear();
