"""Causal retry experiment over the frozen KAN-144 stream state machine."""
from stream import REJECTIONS, RETAIN, SETTLE, Stream, Vote, settled


FAST = 4
EXTENDED = 26


class Retry(Stream):
    """Emit one supported label per segment, with a shorter wait for strict votes."""

    def __init__(self, score, extended=False):
        def supported(prefix):
            # Reserved outcomes cannot shorten an unresolved pause, even
            # when a custom callback returns them in place of a missing vote.
            vote = score(prefix)
            if vote.identity is None or vote.identity in REJECTIONS:
                return Vote(None, None)
            if vote.accepted in REJECTIONS:
                return Vote(vote.identity, None)
            return vote

        super().__init__(supported, retain_ticks=EXTENDED - SETTLE if extended else RETAIN)
        self.policy = "extended" if extended else "fast"

    def push(self, frame):
        # The parent alone handles missing observations, ongoing motion, the
        # feature budget, callback cancellation and ordinary confirmation.
        events = super().push(frame)
        if self.quiet == FAST:
            label = settled(self.votes, strict=True)
            if label is not None:
                # Finish the segment now. Preserve the session clock, scale
                # and pre-roll for a new onset, even for the same predicted ID.
                confirmed = self._send(self.policy, label)
                self._idle()
                return confirmed
        return tuple(e._replace(policy=self.policy) for e in events if e.policy == "settled")
