"""Base class that puts a shield in front of an environment's tool methods.

TRL's `environment_factory` (v1.17.1, `grpo_trainer.py` lines 735-744 and 2470-2481) turns
every public function of the environment class, other than `reset` and `get_reward`, into a
tool, and builds the tool schema from the function's signature and docstring. A subclass of
`ShieldedEnvironment` follows the same rule: when the subclass is defined, each such function
is replaced by a wrapper that asks the shield first. The wrapper keeps the name, signature,
type hints and docstring (`functools.wraps`), so TRL renders the same schema as without the
shield.

A blocked call returns the block message as the tool result, which TRL inserts as a tool
message with mask 0, while the agent's call stays in its turn with mask 1 (B1a report,
Part IV). The base class itself has no public functions, so it adds no tools.
"""

from __future__ import annotations

import functools
import inspect
from collections.abc import Callable, Sequence
from typing import Any

from ltl_shielded_agents.shield.formulas import Event, Spec, make_event
from ltl_shielded_agents.shield.shield import Shield, ShieldStats

NOT_TOOLS = ("reset", "get_reward")


def _is_tool(name: str, value: object) -> bool:
    """True if TRL would treat this class member as a tool."""
    return inspect.isfunction(value) and not name.startswith("_") and name not in NOT_TOOLS


def _shield_method(fn: Callable[..., Any]) -> Callable[..., Any]:
    """Wraps one tool method so that the shield decides whether it runs.

    :param fn: The tool method (first parameter `self`).
    :returns: A function with the same name, signature and docstring.
    """
    signature = inspect.signature(fn)

    @functools.wraps(fn)
    def wrapper(self: ShieldedEnvironment, *args: Any, **kwargs: Any) -> Any:
        # Wrong or missing arguments raise TypeError before the shield sees the call, as they
        # would without the shield. TRL turns the exception into an error tool result.
        bound = signature.bind(self, *args, **kwargs)
        bound.apply_defaults()
        call_args = dict(list(bound.arguments.items())[1:])
        event = make_event(fn.__name__, call_args)
        shield = self._shield
        allowed, message = shield.propose(event)
        if not allowed:
            return message
        version = self._state_version
        try:
            result = fn(self, *args, **kwargs)
        except Exception:
            shield.failed()
            raise
        shield.executed(changed_state=self._state_version != version)
        return result

    wrapper.__lsa_shielded__ = True  # type: ignore[attr-defined]
    return wrapper


class ShieldedEnvironment:
    """Base class for environments whose tools pass through a shield.

    Subclasses define tools as public methods with type hints and Google-style docstrings,
    call `_start_episode` from `reset`, and call `_mark_changed` in every tool that
    changes the persistent state.

    :param shield_mode: One of `off`, `block_warn`, `block_hint`.
    """

    def __init_subclass__(cls, **kwargs: Any) -> None:
        super().__init_subclass__(**kwargs)
        for name, value in list(vars(cls).items()):
            if _is_tool(name, value) and not getattr(value, "__lsa_shielded__", False):
                setattr(cls, name, _shield_method(value))

    def __init__(self, shield_mode: str = "off") -> None:
        self._shield_mode = shield_mode
        self._state_version = 0
        self._shield = Shield(Spec(), shield_mode)

    def _start_episode(self, spec: Spec, candidates: Callable[[], Sequence[Event]] | None) -> None:
        """Installs a fresh shield for a new episode (clears monitor state and counters).

        :param spec: The episode's specification.
        :param candidates: Candidate calls for the allowed-call hint.
        """
        self._state_version = 0
        self._shield = Shield(spec, self._shield_mode, candidates)

    def _mark_changed(self) -> None:
        """Records that the current tool call changed the persistent state."""
        self._state_version += 1

    @property
    def shield_mode(self) -> str:
        """Shield mode of the next episodes (a property, so TRL does not see it as a tool)."""
        return self._shield_mode

    @shield_mode.setter
    def shield_mode(self, mode: str) -> None:
        # Takes effect at the next `_start_episode`, so an episode never changes mode midway
        # (arm A5 switches the shield off between training steps).
        self._shield_mode = mode

    @property
    def shield(self) -> Shield:
        """The shield of the current episode (records, counters, monitor)."""
        return self._shield

    @property
    def shield_stats(self) -> ShieldStats:
        """The counters of the current episode."""
        return self._shield.stats


def add_tools(cls: type[ShieldedEnvironment], functions: Sequence[Callable[..., Any]]) -> None:
    """Adds tool methods to a subclass after its definition, each wrapped by the shield.

    For tools generated at import time (E2 builds its tools from τ²-bench's schemas), which
    cannot be written in the class body.

    :param cls: The environment class.
    :param functions: Functions with first parameter `self`; each is added under its
        `__name__`.
    :raises ValueError: If a function would not be a tool or a member of that name exists.
    """
    for fn in functions:
        name = fn.__name__
        if not _is_tool(name, fn) or hasattr(cls, name):
            raise ValueError(f"cannot add tool {name!r} to {cls.__name__}")
        setattr(cls, name, _shield_method(fn))


def tool_methods(env: object) -> list[Callable[..., Any]]:
    """Returns the bound tool methods of an environment, by TRL's rule.

    :param env: An environment instance.
    :returns: Bound methods, sorted by name (as `inspect.getmembers` returns them).
    """
    return [
        getattr(env, name)
        for name, value in inspect.getmembers(type(env), predicate=inspect.isfunction)
        if _is_tool(name, value)
    ]
