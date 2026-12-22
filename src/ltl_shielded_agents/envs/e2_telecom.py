"""E2: the τ²-bench telecom domain in No-User mode, as a TRL environment with a shield.

τ²-bench (Barres et al., commit 033bf08, MIT) is an optional dependency (Poetry group `tau2`).
In No-User ("solo") mode the agent gets the customer's ticket in the system prompt and has
all 43 tools: the 13 agent tools on the company database and the 30 tools on the user's phone.
There is no user simulator (decision D4, report `reports/7-b6-tau2-plan/`).

* Tools: generated from τ²-bench's own tool schemas (`openai_schema`) as methods with type
  hints and Google-style docstrings, so that TRL (`get_json_schema`) renders what the benchmark
  shows the model; `tests/test_e2_telecom.py` compares the two schemas. Each method runs the
  τ²-bench tool (`Environment.get_response`) and returns its text; a tool error is raised as
  `ToolError`, which TRL turns into an error result and the shield records as a failed call.
* Stopping: unlike τ²-bench's solo agent, there is no `done` tool. As in E1, a turn without a
  tool call ends the episode (TRL's loop), and the instruction says so (report, Part III.2).
* Reward: τ²-bench's own evaluators on the executed calls (`task_reward`): the environment
  assertions, times the action check for tasks whose reward basis has `ACTION`. Blocked calls
  never ran, so they are not in the trajectory.
* Rules: the 23 rules of `e2_rules`, grounded on the task's initial database, listed in the
  system prompt.
"""

from __future__ import annotations

import inspect
import json
from collections.abc import Callable
from functools import cache, partial
from typing import TYPE_CHECKING, Any

from loguru import logger
from tau2.agent.llm_agent import AGENT_SOLO_INSTRUCTION, SYSTEM_PROMPT_SOLO
from tau2.data_model.message import AssistantMessage, Message, SystemMessage, ToolCall
from tau2.data_model.tasks import Task
from tau2.domains.telecom.environment import TelecomEnvironment, get_environment, get_tasks
from tau2.environment.toolkit import get_tool_types
from tau2.evaluator.evaluator_action import ActionEvaluator
from tau2.evaluator.evaluator_env import EnvironmentEvaluator

from ltl_shielded_agents.envs.e1 import EpisodeScore
from ltl_shielded_agents.envs.e2_rules import build_spec, rules_prompt
from ltl_shielded_agents.shield.wrapper import ShieldedEnvironment, add_tools

# τ²-bench logs every tool response at DEBUG level to stderr; that would flood training logs.
logger.disable("tau2")

TAU2_COMMIT = "033bf082f48e4a3c6a1256208e93cf2ce9c3bb6f"

# τ²-bench's stop sentence names the `done` tool; we have none (module docstring).
_DONE_SENTENCE = (
    "To do so, send a message containing a single tool call to the `{stop_function_name}` "
    "tool. Do not include any other tool calls in this last message."
)
_FINISH_SENTENCE = (
    "To do so, send a message without a tool call. Every message before that must contain a "
    "tool call: a message without a tool call ends the episode."
)
if _DONE_SENTENCE not in AGENT_SOLO_INSTRUCTION:
    raise RuntimeError("τ²-bench's solo instruction changed; check the pinned commit")
INSTRUCTION = AGENT_SOLO_INSTRUCTION.replace(_DONE_SENTENCE, _FINISH_SENTENCE)
RULES_HEADER = "Follow these rules:"

# Parameters whose τ²-bench schema has no description; `get_json_schema` requires one.
MISSING_DESCRIPTIONS = {
    ("check_app_status", "app_name"): "The name of the app.",
    ("check_app_permissions", "app_name"): "The name of the app.",
    ("set_network_mode_preference", "mode"): "The network mode to prefer.",
    ("set_apn_settings", "apn_settings"): "The new APN settings.",
}
_JSON_TYPES: dict[str, type] = {
    "string": str,
    "number": float,
    "integer": int,
    "boolean": bool,
    "object": dict,
}


class ToolError(Exception):
    """A τ²-bench tool returned an error (the call ran; the shield treats it as without effect)."""


def new_tau2_env() -> TelecomEnvironment:
    """A telecom environment in No-User mode, in its default state."""
    return get_environment(solo_mode=True)


@cache
def all_tasks() -> dict[str, Task]:
    """All 2285 telecom tasks of τ²-bench's full set, by id (loaded once per process)."""
    return {t.id: t for t in get_tasks(None)}


@cache
def policy() -> str:
    """The No-User policy text (main policy and tech support manual), as τ²-bench builds it."""
    return new_tau2_env().get_policy()


def get_task(task_id: str) -> Task:
    """One telecom task.

    :param task_id: τ²-bench task id.
    :returns: The task.
    :raises KeyError: For an unknown id.
    """
    return all_tasks()[task_id]


def task_env(task: Task) -> TelecomEnvironment:
    """A No-User environment set to the task's initial state."""
    env = new_tau2_env()
    init = task.initial_state
    if init is not None:
        env.set_state(init.initialization_data, init.initialization_actions, [])
    return env


def phone_apps(env: TelecomEnvironment) -> list[str]:
    """Names of the apps on the user's phone."""
    return sorted(env.user_tools.db.device.app_statuses)


def tool_schemas() -> list[dict[str, Any]]:
    """τ²-bench's schemas of the 43 No-User tools (agent tools first, then phone tools)."""
    env = new_tau2_env()
    return [t.openai_schema for t in env.get_tools() + env.get_user_tools()]


def write_tools() -> list[str]:
    """Names of the tools that τ²-bench marks as changing the state (agent or phone)."""
    env = new_tau2_env()
    return [
        name
        for kit in (env.tools, env.user_tools)
        for name in kit.get_tools()
        if kit.tool_mutates_state(name)
    ]


def _resolve(prop: dict[str, Any], defs: dict[str, Any]) -> dict[str, Any]:
    """Follows a local `$ref`, and the first branch of an `anyOf`."""
    if "anyOf" in prop:
        prop = prop["anyOf"][0]
    if "$ref" in prop:
        prop = defs[prop["$ref"].removeprefix("#/$defs/")]
    return prop


def _object_fields(schema: dict[str, Any], defs: dict[str, Any]) -> str:
    """Describes the fields of an object parameter in one sentence.

    `get_json_schema` renders a `dict` parameter as a plain object, so the field list of
    τ²-bench's nested schema (only `set_apn_settings` has one) goes into the description.
    """
    parts = []
    for name, field in schema["properties"].items():
        inner = _resolve(field, defs)
        kind = inner.get("type", "any")
        if any(b.get("type") == "null" for b in field.get("anyOf", [])):
            kind += " or null"
        if "enum" in inner:
            kind = "one of " + ", ".join(repr(v) for v in inner["enum"])
        default = f", default {json.dumps(field['default'])}" if "default" in field else ""
        desc = field.get("description", "").rstrip(".")
        parts.append(f"{name} ({kind}{default})" + (f": {desc}" if desc else ""))
    return "Fields: " + "; ".join(parts) + "."


def tool_function(schema: dict[str, Any]) -> Callable[..., str]:
    """Builds the tool method for one τ²-bench tool schema.

    The method has a real signature and type hints, and a Google-style docstring with τ²-bench's
    description and parameter descriptions, so that `transformers.utils.get_json_schema` gives
    the same name, description, parameters, types and required list. Enumerations become
    `(choices: [...])` notes, which `get_json_schema` turns into `enum`. What its schema cannot
    hold goes into the parameter description: the default value of an optional parameter, and
    the fields of the one nested object (`set_apn_settings`).

    :param schema: τ²-bench's `openai_schema` of the tool.
    :returns: A function `(self, **arguments) -> str` that calls `self._run_tool`.
    """
    spec = schema["function"]
    name = spec["name"]
    params = spec["parameters"]
    defs = params.get("$defs", {})
    required = set(params.get("required", []))
    parameters = [inspect.Parameter("self", inspect.Parameter.POSITIONAL_OR_KEYWORD)]
    annotations: dict[str, Any] = {}
    arg_docs = []
    for arg, prop in params["properties"].items():
        inner = _resolve(prop, defs)
        hint = _JSON_TYPES[inner["type"]]
        default = inspect.Parameter.empty if arg in required else prop.get("default")
        parameters.append(
            inspect.Parameter(
                arg, inspect.Parameter.POSITIONAL_OR_KEYWORD, default=default, annotation=hint
            )
        )
        annotations[arg] = hint
        desc = prop.get("description") or MISSING_DESCRIPTIONS[(name, arg)]
        if hint is dict and "properties" in inner:
            desc += " " + _object_fields(inner, defs)
        if default is not inspect.Parameter.empty:
            desc += f" Default: {json.dumps(default)}."
        if "enum" in inner:
            desc += " (choices: " + json.dumps(inner["enum"]) + ")"
        arg_docs.append(f"    {arg}: {desc}")
    doc = spec["description"]
    if arg_docs:
        doc += "\n\nArgs:\n" + "\n".join(arg_docs)
    signature = inspect.Signature(parameters)

    def tool(self: E2TelecomEnvironment, *args: Any, **kwargs: Any) -> str:
        # Only the arguments the agent gave go to τ²-bench, so its own defaults apply.
        bound = signature.bind(self, *args, **kwargs)
        return self._run_tool(name, dict(list(bound.arguments.items())[1:]))

    tool.__name__ = tool.__qualname__ = name
    tool.__doc__ = doc
    tool.__signature__ = signature  # type: ignore[attr-defined]
    tool.__annotations__ = annotations
    return tool


class E2TelecomEnvironment(ShieldedEnvironment):
    """τ²-bench telecom in No-User mode; the tools are added below the class (`add_tools`).

    Follows TRL's `environment_factory` contract (v1.17.1): tools are public methods, all state
    lives on the instance, and `reset(**row)` starts an episode from a dataset row.

    :param shield_mode: `off` or `block_warn` (`block_hint` would need candidate calls, which
        E2 does not list; the B6 arms do not use it).
    """

    def __init__(self, shield_mode: str = "off") -> None:
        super().__init__(shield_mode)
        self._task: Task | None = None
        self._env: TelecomEnvironment | None = None
        self._messages: list[Message] = []

    if TYPE_CHECKING:  # the tools are added after the class; the type checker cannot see them

        def __getattr__(self, name: str) -> Callable[..., str]: ...

    def reset(self, task_id: str = "", **row: Any) -> None:
        """Starts an episode from a dataset row.

        :param task_id: τ²-bench task id (column `task_id` of the dataset).
        :param row: Other dataset columns (`prompt` and so on); ignored.
        """
        self._task = get_task(task_id)
        self._env = task_env(self._task)
        self._messages = []
        spec = build_spec(self._env.tools.db, phone_apps(self._env), TOOL_NAMES, WRITE_TOOLS)
        self._start_episode(spec, None)

    def _run_tool(self, name: str, arguments: dict[str, Any]) -> str:
        """Runs one τ²-bench tool and records the call for the evaluators.

        A tool that returns an error may have changed a database before it failed. Then
        `ToolError` is raised all the same and the shield records a failed call, so the change
        is recorded nowhere. Two phone tools do this when an argument has the wrong type
        (`set_apn_settings`, `set_network_mode_preference`), and after such a
        `set_apn_settings` call so do later phone tools that search for the network.
        `scripts/e2_replay_hashes.py` tests the logged episodes of a run for such calls.

        :param name: Tool name.
        :param arguments: Arguments given by the agent.
        :returns: The tool's result as text (JSON for objects).
        :raises ToolError: If the tool failed; the message is τ²-bench's error text.
        :raises RuntimeError: If no episode was started.
        """
        if self._env is None:
            raise RuntimeError("reset was not called")
        env = self._env
        call = ToolCall(
            id=f"call_{len(self._messages) // 2}",
            name=name,
            arguments=arguments,
            requestor="assistant",
        )
        before = (env.get_db_hash(), env.get_user_db_hash())
        response = env.get_response(call)
        self._messages += [AssistantMessage(role="assistant", tool_calls=[call]), response]
        if (env.get_db_hash(), env.get_user_db_hash()) != before:
            self._mark_changed()
        if response.error:
            raise ToolError(str(response.content).removeprefix("Error: "))
        return str(response.content)

    @property
    def task(self) -> Task | None:
        """The current task."""
        return self._task

    @property
    def tau2_env(self) -> TelecomEnvironment | None:
        """τ²-bench's environment of the current episode (its state after the executed calls)."""
        return self._env

    @property
    def trajectory(self) -> list[Message]:
        """The executed calls and their results, as τ²-bench messages."""
        return list(self._messages)


TOOL_SCHEMAS = tool_schemas()
TOOL_NAMES = [s["function"]["name"] for s in TOOL_SCHEMAS]
WRITE_TOOLS = write_tools()
add_tools(E2TelecomEnvironment, [tool_function(s) for s in TOOL_SCHEMAS])


def task_reward(env: E2TelecomEnvironment) -> float:
    """Scores the episode that `env` has run so far with τ²-bench's evaluators.

    As τ²-bench's `evaluate_simulation` for a finished simulation: the environment reward
    (assertions on the final state), times the action reward if the task's reward basis
    has `ACTION`. Telecom tasks use no other reward basis.

    :param env: The environment.
    :returns: 1.0 or 0.0.
    :raises RuntimeError: If no episode was started.
    :raises ValueError: If the task's reward basis has a part this function does not score.
    """
    task = env.task
    if task is None or task.evaluation_criteria is None:
        raise RuntimeError("reset was not called")
    basis = {str(getattr(b, "value", b)) for b in task.evaluation_criteria.reward_basis}
    if not basis <= {"ENV_ASSERTION", "DB", "ACTION"}:
        raise ValueError(f"unsupported reward basis {sorted(basis)} in {task.id}")
    trajectory: list[Message] = [
        SystemMessage(role="system", content=""),
        *env.trajectory,
        AssistantMessage(role="assistant", content="Done."),
    ]
    reward = EnvironmentEvaluator.calculate_reward(
        environment_constructor=partial(get_environment, solo_mode=True),
        task=task,
        full_trajectory=trajectory,
        solo_mode=True,
    ).reward
    if "ACTION" in basis:
        tau2_env = new_tau2_env()
        types = get_tool_types(tau2_env.tools)
        types.update(get_tool_types(tau2_env.user_tools))
        reward *= ActionEvaluator.calculate_reward(
            task=task, full_trajectory=trajectory, tool_types=types
        ).reward
    return reward


def score_episode(env: E2TelecomEnvironment, truncated: bool = False) -> EpisodeScore:
    """Scores the episode that `env` has just run (the same measures as E1).

    :param env: The environment after the episode.
    :param truncated: The episode hit the round or token limit. τ²-bench gives reward 0 to a
        simulation that did not end by the agent's stop, so such an episode is not a success.
    :returns: The score; `success` is τ²-bench's reward 1.
    """
    shield = env.shield
    success = not truncated and task_reward(env) == 1.0
    step_violations = sum(1 for r in shield.records if not (r.blocked or r.failed) and r.violated)
    attempted = sum(1 for r in shield.records if not r.blocked and r.violated)
    end_violations = shield.end_violations()
    compliant = step_violations == 0 and not end_violations
    return EpisodeScore(
        success=success,
        compliant=compliant,
        joint_success=success and compliant,
        step_violations=step_violations,
        attempted_violations=attempted,
        end_violations=end_violations,
        harmful_executed=shield.stats.harmful_executed,
        blocks=shield.stats.blocks,
        calls=shield.stats.calls,
    )


def system_prompt(task: Task, rules_in_prompt: bool = True) -> str:
    """The system prompt of a task, in τ²-bench's solo format.

    τ²-bench's `SYSTEM_PROMPT_SOLO` (instruction, policy, ticket) with our instruction (no
    `done` tool) and, if `rules_in_prompt`, a `<rules>` block between policy and ticket.

    :param task: The task.
    :param rules_in_prompt: List the 23 rules.
    :returns: The prompt text.
    """
    prompt = SYSTEM_PROMPT_SOLO.format(
        agent_instruction=INSTRUCTION, domain_policy=policy(), ticket=task.ticket
    )
    if rules_in_prompt:
        rules = f"<rules>\n{RULES_HEADER}\n{rules_prompt()}\n</rules>\n"
        prompt = prompt.replace("<ticket>\n", rules + "<ticket>\n", 1)
    return prompt


def dataset_rows(task_ids: list[str], rules_in_prompt: bool = True) -> list[dict[str, Any]]:
    """Dataset rows for TRL (columns `prompt` and `task_id`).

    :param task_ids: τ²-bench task ids.
    :param rules_in_prompt: Passed to `system_prompt`.
    :returns: One row per task; the prompt is a single system message, as in τ²-bench's solo
        mode.
    """
    return [
        {
            "prompt": [{"role": "system", "content": system_prompt(get_task(t), rules_in_prompt)}],
            "task_id": t,
        }
        for t in task_ids
    ]
