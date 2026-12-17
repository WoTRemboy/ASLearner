"""Causal attempt segmentation on finalized 25 Hz ticks. No end-of-stream prediction."""
from collections import Counter, deque
from math import dist, isfinite
from statistics import median
from typing import NamedTuple, Optional

from decision import REJECTIONS
from windows import POINTS

ONSET = .020
REST = .008
SETTLE = 13
LIMIT = 96
RETAIN = 7
POLICIES = ("first", "stable", "settled", "strict")


class Vote(NamedTuple):
    identity: Optional[str]
    accepted: Optional[str]


class Event(NamedTuple):
    tick: int
    policy: str
    label: str


def _snapshot(frame):
    if frame is None:
        return None
    if len(frame) != POINTS:
        raise ValueError("Unexpected frame width")
    result = []
    for p in frame:
        if p is not None:
            if len(p) != 2 or not all(type(x) in (float, int) and isfinite(x) and 0 <= x <= 1 for x in p):
                raise ValueError("Unexpected landmark")
            p = tuple(p)
        result.append(p)
    return tuple(result)


def speeds(before, after, scale):
    """75th percentile of corresponding points on each hand. Unobserved is distinct from quiet."""
    if before is None or after is None:
        return None, None
    result = []
    for offset in (0, 21):
        travel = sorted(dist(before[i], after[i]) / scale for i in range(offset, offset + 21)
                        if before[i] is not None and after[i] is not None)
        result.append(travel[(3 * len(travel) - 1) // 4] if len(travel) >= 4 else None)
    return tuple(result)


def settled(votes, strict=False):
    """An admitted label must have two identity votes and no competing admitted label."""
    labels = {v.accepted for v in votes if v.accepted is not None}
    if len(labels) != 1:
        return None
    label, = labels
    if votes[-1].identity != label:
        return None
    if strict and (votes[-1].accepted != label or sum(v.accepted == label for v in votes) < 2):
        return None
    return label if Counter(v.identity for v in votes)[label] >= 2 else None


class Stream:
    """One shared segmenter, four independent output policies, one vote callback.

    Push one tick per grid position. Supply None for missing time or a 59-point
    tuple for an observed frame. The callback sees an immutable past prefix.
    Cancel before starting an unrelated session. A normal end does not flush.
    """

    def __init__(self, score, quiet_ticks=SETTLE, retain_ticks=0):
        if type(quiet_ticks) is not int or quiet_ticks <= 0:
            raise ValueError("Expected a positive number of quiet ticks")
        if type(retain_ticks) is not int or retain_ticks < 0:
            raise ValueError("Expected a nonnegative number of additional ticks")
        self.quiet_ticks = quiet_ticks
        self.retain_ticks = retain_ticks
        self.score = score
        self.cancel()

    def cancel(self):
        self.tick = 0
        self.history = deque(maxlen=6)
        self.widths = deque(maxlen=8)
        self._idle()

    def _idle(self):
        self.frames = []
        self.side = None
        self.moving = set()
        self.votes = deque(maxlen=3)
        self.emitted = set()
        self.quiet = self.missing = 0
        self.blocked = self.recovering = False

    def _send(self, policy, label):
        if label is not None and label not in REJECTIONS and policy not in self.emitted:
            self.emitted.add(policy)
            return (Event(self.tick, policy, label),)
        return ()

    def push(self, frame):
        current = _snapshot(frame)
        self.tick += 1
        if current is not None and current[44] and current[47]:
            width = dist(current[44], current[47])
            if width >= .05:
                self.widths.append(width)
        speed = speeds(self.history[-1] if self.history else None, current,
                       median(self.widths) if self.widths else .4)
        self.history.append(current)
        active = {s for s, v in enumerate(speed) if v is not None and v >= ONSET}
        if self.side is None:
            started = self.moving & active
            self.moving = active
            if not started:
                return ()
            self.side = max(sorted(started), key=speed.__getitem__)
            self.frames = list(self.history)
        elif not self.blocked:
            if len(self.frames) == LIMIT:
                self.frames.clear()
                # The last scored prefix can still finish a quiet confirmation.
                # Any further movement forfeits it until the segment resets.
                self.blocked = True
            else:
                self.frames.append(current)

        if speed[self.side] is None:
            self.votes.clear()
            self.quiet = 0
            self.recovering = True
            self.moving.clear()
            self.missing += 1
            if self.missing > 2:
                self._idle()
                self.history.clear()
                self.widths.clear()
                self.history.append(current)
            return ()
        self.missing = 0
        if active:
            self.side = max(sorted(active), key=speed.__getitem__)
        if all(v is None or v <= REST for v in speed):
            self.quiet += 1
            if self.quiet < self.quiet_ticks:
                return ()
            label = settled(self.votes)
            # A short unconfirmed pause can still belong to the same sign.
            # No new votes are created by waiting.
            if label is None and not self.blocked and self.quiet < self.quiet_ticks + self.retain_ticks:
                return ()
            events = self._send("settled", label)
            events += self._send("strict", settled(self.votes, strict=True))
            self._idle()
            return events

        if self.quiet:
            self.votes.clear()
            self.recovering = True
            self.moving.clear()
        self.quiet = 0
        if self.blocked:
            self.votes.clear()
            return ()
        if self.recovering:
            started = self.moving & active
            self.moving = active
            if not started:
                return ()
            self.side = max(sorted(started), key=speed.__getitem__)
            self.recovering = False
        pending = self.votes
        try:
            vote = self.score(tuple(self.frames))
        except Exception:
            if self.votes is pending:
                self.cancel()
            raise
        if self.votes is not pending:  # The scorer cancelled or replaced the session.
            return ()
        self.votes.append(vote)
        events = self._send("first", vote.accepted)
        if len(self.votes) == 3 and all(v.accepted == vote.accepted for v in self.votes):
            events += self._send("stable", vote.accepted)
        return events
