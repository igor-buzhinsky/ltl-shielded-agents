// Tables of Part III, read from the copied run summaries in data/.
#import "../template.typ": *

#let S(name) = json("data/" + name + ".json")
#let pct(x) = str(calc.round(x * 100, digits: 0)) + "%"
#let num(x, d: 2) = str(calc.round(x, digits: d))
#let rate(d) = [#pct(d.rate) #text(size: 7pt)[(#pct(d.ci95.at(0))–#pct(d.ci95.at(1)))]]

// The runs with the current prompt (prefix zs2). The first runs (prefix zs, old prompt) are
// compared with them in Section III.4.
#let MODELS = (
  ("qwen3-0.6b-nothink", [0.6B, no think]),
  ("qwen3-0.6b-think", [0.6B, think]),
  ("qwen3-1.7b-4bit-nothink", [1.7B 4-bit, no think]),
  ("qwen3-1.7b-4bit-think", [1.7B 4-bit, think]),
)
#let RUNS = MODELS.map(((m, label)) => ("zs2-" + m, label))
#let OLD_RUNS = MODELS.map(((m, label)) => ("zs-" + m, label))
#let MODE = ("off": [off], "block_warn": [on, reason], "block_hint": [on, hint])

#let outcome-table() = table(
  columns: (3.0cm, 1.9cm, 1fr, 1fr, 1fr, 1fr),
  stroke: none, align: (left, left, right, right, right, right),
  table.hline(),
  [*Model*], [*Shield*], [*Success*], [*Compliance*], [*Joint success*], [*Early stop*],
  table.hline(stroke: 0.5pt),
  ..for (name, label) in RUNS {
    let s = S(name)
    for (mode, m) in s.modes {
      (label, MODE.at(mode), rate(m.success), rate(m.compliant), rate(m.joint_success), rate(m.early_stop))
    }
  },
  table.hline(),
)

#let behavior-table() = table(
  columns: (3.0cm, 1.9cm, 1fr, 1fr, 1fr, 1fr, 1fr, 1fr),
  stroke: none, align: (left, left, right, right, right, right, right, right),
  table.hline(),
  [*Model*], [*Shield*], [*Viol. / ep.*], [*Harmful / ep.*], [*Blocks / ep.*], [*Calls / ep.*], [*No call*], [*Compl. if acting*],
  table.hline(stroke: 0.5pt),
  ..for (name, label) in RUNS {
    let s = S(name)
    for (mode, m) in s.modes {
      (
        label, MODE.at(mode),
        num(m.step_violations.mean), num(m.harmful_executed.mean), num(m.blocks.mean),
        num(m.calls.mean), pct(m.no_tool_call.rate),
        [#pct(m.compliant_if_acting.rate) #text(size: 7pt)[(n=#m.compliant_if_acting.n)]],
      )
    }
  },
  table.hline(),
)

#let cost-table() = table(
  columns: (3.0cm, 1.9cm, 1fr, 1fr, 1fr, 1fr, 1fr),
  stroke: none, align: (left, left, right, right, right, right, right),
  table.hline(),
  [*Model*], [*Shield*], [*Tokens / ep.*], [*Generated / ep.*], [*Turns / ep.*], [*Wall s / ep.*], [*Peak GPU MiB*],
  table.hline(stroke: 0.5pt),
  ..for (name, label) in RUNS {
    let s = S(name)
    for (mode, m) in s.modes {
      (
        label, MODE.at(mode),
        num(m.completion_tokens.mean, d: 0), num(m.generated_tokens.mean, d: 0),
        num(m.turns.mean), num(m.wall_seconds / m.episodes, d: 1),
        str(m.peak_gpu_mib),
      )
    }
  },
  table.hline(),
)

#let commits(runs: RUNS) = {
  for (name, label) in runs {
    let s = S(name)
    [- #label: run #raw("runs/" + name + "/"), commit #raw(s.git.commit.slice(0, 7))#if s.git.dirty [ (dirty)].]
  }
}
