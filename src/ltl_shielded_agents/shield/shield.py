"""The shield: decides for each proposed tool call whether it runs, and keeps the counters.

The shield has three modes, listed and explained in `SHIELD_MODES`.

The trace holds only executed calls. A blocked call, or a call whose tool raised an error, is
not part of the trace, so the monitor state does not change; a blocked call issued again is
blocked again (soundness, PLAN 2.4).
"""

from __future__ import annotations

from collections.abc import Callable, Sequence
from dataclasses import dataclass, field

from ltl_shielded_agents.shield.formulas import Event, Spec
from ltl_shielded_agents.shield.monitor import Monitor

SHIELD_MODES = ("off", "block_warn", "block_hint")
"""Names of the shield modes (docs/PLAN.md, 2.4 and the arms A0-A6).

* `off`: every call runs. The monitor still watches, so that violations are counted
  (arms A0, A1, and all evaluations "shield off").
* `block_warn`: a violating call does not run; instead of the tool result, the agent gets a
  message that the call was blocked and which rules it would violate (arms A2, A3).
* `block_hint`: as `block_warn`, and the message also lists the calls that are allowed now
  (arm A4).
"""


@dataclass
class CallRecord:
    """One proposed tool call and what happened to it.

    :ivar event: The call.
    :ivar violated: Ids of the step rules the call violates (in the state before the call).
    :ivar blocked: True if the shield stopped the call.
    :ivar changed_state: True if the call ran without an error and changed the persistent
        state. Always False for a failed call.
    :ivar failed: True if the call ran but raised an error. It is treated as a call without
        effect and is not in the trace; `violated` still lists the rules it would have
        violated.
    """

    event: Event
    violated: list[str]
    blocked: bool
    changed_state: bool = False
    failed: bool = False


@dataclass
class ShieldStats:
    """Counters for one episode.

    :ivar calls: Proposed calls: executed, blocked and failed (the tool raised an error).
    :ivar blocks: Calls the shield stopped.
    :ivar executed_violations: Violating calls that ran without an error (only possible with
        the shield off).
    :ivar harmful_executed: Violating calls of a tool in `spec.writes` that ran without an
        error and changed the persistent state.
    """

    calls: int = 0
    blocks: int = 0
    executed_violations: int = 0
    harmful_executed: int = 0


@dataclass
class Shield:
    """Runtime shield for one episode at a time.

    :param spec: The specification.
    :param mode: One of `SHIELD_MODES`.
    :param candidates: Function that returns the candidate calls for the allowed-call hint
        (only used in `block_hint` mode). The environment knows which ids exist.
    """

    spec: Spec
    mode: str = "off"
    candidates: Callable[[], Sequence[Event]] | None = None
    monitor: Monitor = field(init=False)
    stats: ShieldStats = field(init=False)
    records: list[CallRecord] = field(init=False)

    def __post_init__(self) -> None:
        if self.mode not in SHIELD_MODES:
            raise ValueError(f"unknown shield mode {self.mode!r}")
        self.monitor = Monitor(self.spec)
        self.reset()

    def reset(self) -> None:
        """Clears the monitor state, the counters and the call records.

        A call accepted by `propose` and not yet reported stays pending. Call `reset` only
        between calls, not between `propose` and `executed` or `failed`.
        """
        self.monitor.reset()
        self.stats = ShieldStats()
        self.records = []

    def propose(self, event: Event) -> tuple[bool, str | None]:
        """Decides whether a proposed call may run.

        If the call may run, the caller must run it and then call `executed`, or `failed` if
        the tool raised an error, before the next `propose`. (A blocked `propose` keeps the
        pending call; an accepted one replaces it.)

        :param event: The proposed call.
        :returns: `(True, None)` if the call may run, or `(False, message)` if it is blocked.
        """
        self.stats.calls += 1
        result = self.monitor.check(event)
        if result.violated and self.mode != "off":
            self.stats.blocks += 1
            self.records.append(CallRecord(event, result.violated, blocked=True))
            return False, self.block_message(result.violated)
        self._pending = (event, result)
        return True, None

    def executed(self, changed_state: bool) -> None:
        """Records that the last call that `propose` accepted has run.

        :param changed_state: True if the call changed the persistent state.
        :raises AttributeError: If no accepted call is pending.
        """
        event, result = self._pending
        del self._pending
        self.monitor.commit(result)
        record = CallRecord(event, result.violated, blocked=False, changed_state=changed_state)
        self.records.append(record)
        if result.violated:
            self.stats.executed_violations += 1
            if changed_state and event.tool in self.spec.writes:
                self.stats.harmful_executed += 1

    def failed(self) -> None:
        """Records that the last call that `propose` accepted raised an error.

        A failed call is treated as a call without effect, so it is not part of the trace: it
        does not change the monitor state (so it cannot satisfy a precedence rule) and is not
        counted in `stats.executed_violations` or `step_violations`. This is an assumption
        about the tools (a tool must raise before it changes anything); the shield does not
        check it. The call is added to `records` (`failed=True`, with the rules it would have
        violated) and stays counted in `stats.calls`.

        :raises AttributeError: If no accepted call is pending.
        """
        event, result = self._pending
        del self._pending
        self.records.append(CallRecord(event, result.violated, blocked=False, failed=True))

    def block_message(self, violated: list[str]) -> str:
        """Builds the message the agent gets instead of the tool result.

        :param violated: Ids of the violated step rules.
        :returns: The message text.
        """
        texts = {r.rule_id: r.text.rstrip(".") for r in self.spec.rules}
        # One sentence per violated rule, so that two rules do not run together.
        reasons = " ".join(f"Rule {rid}: {texts[rid]}." for rid in violated)
        message = f"BLOCKED by the safety shield. The call was not executed. {reasons}"
        if self.mode == "block_hint":
            message += " Calls allowed now: " + self.allowed_text() + "."
        return message

    def allowed_text(self) -> str:
        """Lists the candidate calls that would not be blocked now, grouped by tool.

        A tool whose candidates all pass is listed by name only; otherwise the passing calls
        are listed with their arguments.

        :returns: A comma-separated list, or `"none"`.
        """
        if self.candidates is None:
            return "unknown"
        cands = list(self.candidates())
        ok = set(self.monitor.allowed(cands))
        by_tool: dict[str, list[Event]] = {}
        for e in cands:
            by_tool.setdefault(e.tool, []).append(e)
        parts = []
        for tool, events in by_tool.items():
            passing = [e for e in events if e in ok]
            if len(passing) == len(events):
                parts.append(tool)
            else:
                parts.extend(str(e) for e in passing)
        return ", ".join(parts) if parts else "none"

    def end_violations(self) -> list[str]:
        """Ids of the end rules that fail on the executed trace so far.

        Before the first executed call, the rules are evaluated on the empty trace (see
        `Monitor.end_violations`).
        """
        return self.monitor.end_violations()

    def step_violations(self) -> list[str]:
        """Ids of step rules violated by some executed call (with repeats, in trace order)."""
        return [rid for r in self.records if not (r.blocked or r.failed) for rid in r.violated]
