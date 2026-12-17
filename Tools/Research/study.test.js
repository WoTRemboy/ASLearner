"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const LayoutPair = require("./study.js");

function fixture(order = "AB") {
    let id = 0;
    let clock = 1000;
    const pair = new LayoutPair(order, "Desktop host", "150", true, () => ++id, () => clock);
    return { pair, after(ms) { clock += ms; } };
}

for (const order of ["AB", "BA"]) {
    test(order + " preserves IDs, first events and the direction of the comparison", () => {
        const { pair, after } = fixture(order);
        for (const variant of order) {
            const a = variant === "A";
            pair.open("402x874");
            assert.equal(pair.trial.variant, variant);
            pair.help();
            pair.cue();
            after(a ? 340 : 420);
            pair.start("402x874");
            after(20);
            pair.start("402x874");
            pair.help();
            if (a) pair.help();
            pair.resize("320x568");
            after(250);
            pair.settle("320x568");
            pair.observe(a, !a);
            pair.cue();
            after(32);
            pair.cue();
            after(a ? 212 : 100);
            pair.finish("complete", "320x568");
            pair.help();
            pair.finish("cancelled");
        }
        assert.equal(pair.phase, "complete");
        assert.equal(pair.data.mode, "synthetic");
        const ids = pair.data.trials.map(t => t.attempt);
        assert.equal(new Set([pair.data.pair, ...ids]).size, 3);
        assert.deepEqual(pair.comparison(), {
            preparationMs: 80, helpReopens: -1, discoveryMs: -112, handsCovered: -1, referenceCovered: 1,
        });
    });
}

test("Stop without a cue and unobserved overlap stay unknown", () => {
    const { pair } = fixture();
    for (const _ of "AB") {
        pair.open("402x874");
        pair.start("402x874");
        pair.observe(true, true);
        pair.finish("complete", "402x874");
        pair.cue();
        assert.equal(pair.trial.stopMs, 0);
        assert.equal(pair.trial.cueMs, null);
        assert.equal(pair.trial.referenceCovered, null);
    }
    assert.equal(pair.comparison().discoveryMs, null);
    assert.equal(pair.comparison().handsCovered, null);
});

test("A resize preserves the active attempt and invalidates old flags", () => {
    const { pair } = fixture();
    pair.open("402x874");
    pair.start("402x874");
    const id = pair.trial.attempt;
    pair.resize("320x568");
    pair.settle("320x568");
    pair.observe(true, true);
    pair.resize("360x720");
    assert.equal(pair.trial.attempt, id);
    assert.equal(pair.trial.handsCovered, null);
    assert.equal(pair.trial.referenceCovered, null);
    pair.finish("complete", "360x720");
    pair.open("402x874");
    pair.start("402x874");
    pair.finish("complete", "402x874");
    assert.equal(pair.comparison(), null);
});

test("Preparation changes disqualify a pair even if both attempts end at the same size", () => {
    for (const initial of ["320x568", "402x874"]) {
        const { pair } = fixture();
        pair.open("402x874");
        if (initial === "402x874") pair.resize("320x568"); // Resized and then restored.
        pair.start(initial);
        assert.equal(pair.trial.startSize, initial);
        assert.equal(pair.trial.preparationChanged, true);
        pair.finish("complete", "402x874");
        pair.open("402x874");
        pair.start("402x874");
        pair.finish("complete", "402x874");
        assert.equal(pair.comparison(), null);
    }
});

test("Stop before resize settles records the actual size and excludes mismatched pairs", () => {
    const { pair, after } = fixture();
    pair.open("402x874");
    pair.start("402x874");
    pair.resize("320x568");
    after(90);
    pair.observe(true, true);
    pair.finish("complete", "320x568");
    pair.settle("320x568");
    assert.equal(pair.trial.stopSize, "320x568");
    assert.equal(pair.trial.resized, null);
    assert.equal(pair.trial.handsCovered, null);
    pair.open("402x874");
    pair.start("402x874");
    pair.finish("complete", "402x874");
    assert.equal(pair.comparison(), null);
});

test("Stop before the resize callback drops stale observations", () => {
    const { pair, after } = fixture();
    pair.open("402x874");
    pair.start("402x874");
    pair.resize("320x568");
    after(250);
    pair.settle("320x568");
    pair.observe(true, false);
    pair.finish("complete", "360x720");
    assert.equal(pair.trial.stopSize, "360x720");
    assert.equal(pair.trial.resized, null);
    assert.equal(pair.trial.handsCovered, null);
    assert.equal(pair.trial.referenceCovered, null);
});

test("Cancelled and interrupted pairs never enter comparisons", () => {
    for (const reason of ["cancelled", "incomplete"]) {
        const { pair } = fixture();
        pair.open("402x874");
        pair.start("402x874");
        pair.finish("complete", "402x874");
        pair.open("402x874");
        if (reason === "incomplete") pair.start("402x874");
        pair.finish(reason);
        pair.open("402x874");
        assert.equal(pair.phase, reason);
        assert.equal(pair.trial.stopMs, null);
        assert.equal(pair.trial.startMs, reason === "cancelled" ? null : 0);
        assert.equal(pair.comparison(), null);
    }
});

test("The instrument references the bundled example, exact cue and local elements", () => {
    const read = name => fs.readFileSync(path.join(__dirname, name), "utf8");
    const html = read("index.html");
    const script = read("layout.js");
    const cue = html.match(/<p id="hint"[^>]*>([^<]+)<\/p>/)[1];
    assert.ok(read("../../ASLearner/Resources/GestureRepository.swift").includes('"' + cue + '"'));
    assert.ok(read("../../ASLearner/Resources/Maya/MayaCredits.txt").includes("476-a"));
    assert.ok(script.includes("../../ASLearner/Resources/Maya/476-a.gif"));
    assert.ok(fs.existsSync(path.join(__dirname, "../../ASLearner/Resources/Maya/476-a.gif")));
    for (const [, id] of script.matchAll(/byId\("([^"]+)"\)/g)) assert.ok(html.includes('id="' + id + '"'), id);
    for (const [, file] of html.matchAll(/(?:src|href)="([^"]+)"/g)) {
        assert.ok(fs.existsSync(path.join(__dirname, file)), file);
    }
});

test("A different replay phase or count prevents a paired comparison", () => {
    for (const order of ["AB", "BA"]) {
        for (const second of ["same", "later", "never"]) {
            const { pair } = fixture(order);
            for (const mode of ["same", second]) {
                pair.open("402x874");
                if (mode === "same") pair.toggleExample();
                pair.start("402x874");
                if (mode === "later") pair.toggleExample();
                pair.finish("complete", "402x874");
                pair.toggleExample();
            }
            assert.deepEqual(pair.data.trials[0].playback, ["instruction"]);
            assert.equal(pair.comparison() !== null, second === "same");
        }
    }
});
