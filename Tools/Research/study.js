"use strict";

// Only elapsed times and anonymous study IDs leave this state machine.
class LayoutPair {
    constructor(order, device, textSize, synthetic, id = () => crypto.randomUUID(), now = () => performance.now()) {
        if (!["AB", "BA"].includes(order)) throw new Error("Invalid order");
        this.now = now;
        this.id = id;
        this.data = { mode: synthetic ? "synthetic" : "participant", pair: id(), order, device, textSize, reference: "476-a v6", status: "ready", trials: [] };
    }

    get trial() { return this.data.trials.at(-1); }
    get phase() { return this.data.status; }
    elapsed() { return Math.round(this.now() - this.opened); }

    open(size) {
        if (this.phase !== "ready") return;
        this.opened = this.now();
        this.data.trials.push({
            attempt: this.id(), variant: this.data.order[this.data.trials.length],
            size, startSize: null, stopSize: null, preparationChanged: false,
            status: "instruction", startMs: null, playback: [], helpMs: [], cueMs: null, stopMs: null,
            discoveryMs: null, resized: null, handsCovered: null, referenceCovered: null,
        });
        this.data.status = "instruction";
    }

    start(size) {
        if (this.phase !== "instruction") return;
        this.resize(size);
        this.trial.startSize = size;
        this.pendingSize = null;
        this.trial.startMs = this.elapsed();
        this.data.status = this.trial.status = "active";
    }

    toggleExample() {
        if (this.phase === "instruction" || this.phase === "active") {
            this.trial.playback.push(this.phase);
        }
    }

    help() {
        if (this.phase === "active") this.trial.helpMs.push(this.elapsed());
    }

    resize(size) {
        const t = this.trial;
        if (this.phase === "instruction" && size !== t.size) t.preparationChanged = true;
        if (this.phase !== "active") return;
        this.pendingSize = size;
        t.resized = t.handsCovered = t.referenceCovered = null;
    }

    settle(size) {
        if (this.phase !== "active" || size !== this.pendingSize || size === this.trial.startSize) return;
        this.trial.resized = { size, ms: this.elapsed() };
    }

    observe(hands, reference) {
        if (this.phase !== "active" || !this.trial.resized) return;
        this.trial.handsCovered = hands;
        this.trial.referenceCovered = reference;
    }

    cue() {
        if (this.phase === "active" && this.trial.cueMs === null) this.trial.cueMs = this.elapsed();
    }

    finish(reason, size) {
        if (!["active", "instruction"].includes(this.phase)) return;
        const t = this.trial;
        if (reason === "complete" && this.phase === "active") {
            t.stopMs = this.elapsed();
            t.stopSize = size;
            // Stop can precede both ResizeObserver and the settling timer.
            if (t.resized?.size !== size) this.resize(size);
            if (t.cueMs !== null) t.discoveryMs = t.stopMs - t.cueMs;
            this.data.status = this.data.trials.length === 2 ? "complete" : "ready";
        } else if (["cancelled", "incomplete"].includes(reason)) {
            this.data.status = reason;
        } else return;
        t.status = reason;
    }

    comparison() {
        if (this.phase !== "complete") return null;
        const a = this.data.trials.find(t => t.variant === "A");
        const b = this.data.trials.find(t => t.variant === "B");
        if (a.preparationChanged || b.preparationChanged || !a.startSize || !a.stopSize ||
            a.startSize !== b.startSize || a.stopSize !== b.stopSize ||
            a.playback.join() !== b.playback.join()) return null;
        const delta = key => a[key] === null || b[key] === null ? null : Number(b[key]) - Number(a[key]);
        return {
            preparationMs: delta("startMs"), helpReopens: b.helpMs.length - a.helpMs.length,
            discoveryMs: delta("discoveryMs"), handsCovered: delta("handsCovered"),
            referenceCovered: delta("referenceCovered"),
        };
    }
}

if (typeof module !== "undefined") module.exports = LayoutPair;
