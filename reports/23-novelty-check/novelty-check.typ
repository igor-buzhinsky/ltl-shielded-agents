#import "../template.typ": *
#show: report.with(
  title: [B7 part 0: bibliography check and novelty search],
  subtitle: [The search of 17.12.2026 found one close paper, PVST (arXiv 2610.19372, 14.10.2026), which the search of 10.11.2026 missed. It trains a tool-using agent offline (SFT and DPO) from the verdicts of a policy gate and evaluates it with the gate off and on. It does not do our comparison, but it contradicts one sentence of our contributions. Igor chose option 1 on 17.12.2026; it is applied to the paper (Part IV, decision note)],
  date: "17.12.2026",
)

#howtoread
This report answers one question: does work published since the novelty searches of 07.11 and 10.11.2026 do our comparison, or weaken the novelty statement of the paper's introduction? Part I says what was checked in this session (bibliography, cited sentences, search). Part II describes the one close paper, PVST, from its full text. Part III compares it with our paper sentence by sentence. Part IV gives options for Igor.

Blue boxes give the one idea to remember. Orange boxes give limitations. Green boxes say what a finding means for the project. Grey boxes summarize a part. Reading level: PVST was read in full (main text and Appendices A–D); the other papers named here only as far as `docs/LITERATURE.md` records (mostly abstracts, for papers that turned out not to be close). *Fact* marks what a source states; *inference* marks my reading.

#outline(depth: 2, indent: 1.5em)

= What was checked

== Bibliography and cited sentences

#motivation The paper must cite the right version of each paper, and every sentence that cites a paper must say what that paper says (docs/PLAN.md, 6.2).

*Facts.* All 33 entries of `references.bib` were checked against the arXiv API, Crossref DOI records and the publishers' pages (PMLR, OpenReview, IJCAI, LIPIcs, MLSys). Eight preprints have since appeared at a venue and are now cited in that version: AgentSpec (ICSE 2026), ProbGuard (ASE 2026), GuardAgent (ICML 2025, with a shorter title), the Safety Chip (ICRA 2024), Search-R1 (COLM 2025), $tau$-bench (ICLR 2025), $tau^2$-bench (ICML 2026) and Yang et al. (MLSys 2024, with a longer title). Jansen et al. now have the title suffix "(Invited Paper)" and the author name "Alex Serban" as LIPIcs prints them. Other entries gained pages, volumes and DOIs. Every entry points to the right paper; the remaining preprints (DeepSeekMath, AgentLTL, ContrAgent, SiLR, MENTOR, Agentic-DPO, Modecrua et al., Sha et al.) have no venue version yet.

Every sentence of `main.tex` with a citation was checked against the text of the cited paper. Five sentences were wrong or inexact and were fixed:
- Schneider (2000): security automata "enforce exactly the safety properties". The paper proves only one direction and says the converse does not hold (§2, §4). Now: "can enforce only safety properties (though not every safety property)".
- Modecrua et al. (2026): "does not check the procedure at all". Their per-turn rewards compare each turn with the gold tool calls (§4.1). Now: it rewards the final state and agreement with the gold calls, but checks no rule of the domain policy.
- GuardAgent: "LLM-based reasoning over extracted rules". GuardAgent gets its rules as given requests and turns them into code (§4.1). Now said separately for ShieldAgent and GuardAgent.
- LoCo-LMs: "factual consistency". The paper is about logical consistency with facts and rules (§3). Fixed.
- Agentic-DPO: "the corrected step as the preferred one". The chosen action is the expert's and the rejected one is sampled from the model (§3.2). Fixed.
One sentence got a supporting citation: "any LTLf formula yields [a reward machine]" now also cites De Giacomo and Vardi for LTLf being regular. All numbers that the paper takes from other papers (ContrAgent's Table 2 and Table 9, Carr et al.'s Table 1, AgentDojo replay) were re-checked and are right.

== The novelty search

*Facts.* Seven web searches (extended mode), 14 arXiv API searches restricted to papers submitted 01.11.–17.12.2026, and OpenReview searches. The queries and all results are in `docs/LITERATURE.md` (17.12.2026). Topics: LLM agents trained with RL while a shield, gate, guard or monitor acts in the rollouts; evaluation with the enforcement removed; violations executed during training; SFT or preference training on shield-corrected traces.

Result: no paper trains an LLM agent with RL while a shield blocks calls in the rollouts, compares this with training without it, or counts the violations executed during training. Several new papers enforce rules at inference time only (LeanGuard, Soteria, NOMOS, a learned safety-game shield). One paper, published before our search of 10.11.2026 and missed by it, trains an agent from a gate's verdicts: PVST.

#summary[Bibliography: venue versions and details fixed, no wrong reference. Five cited sentences fixed, one citation added, all cited numbers right. Search: one close paper, PVST, that uses a gate's verdicts to train the agent offline.]

= PVST: policy-verified self-training

== Setting and method

*Facts (Yu, arXiv 2610.19372v1, 14.10.2026; read in full).* A deterministic tool-call gate is compiled from a written policy by the author's earlier compiler NOMOS (arXiv 2610.11030). The gate denies a call when a predicate holds (for example, the recipient was not named by the user). The agent is Qwen3-8B with LoRA, on three AgentDojo suites under prompt injection.

The agent's own rollouts are collected *with the gate off*; the gate then *replays* each stored trajectory and counts the calls it would have denied, $v(tau)$ (§3.2). The trajectory's reward would be $u(tau) - lambda v(tau)$ with $u$ = task success, but the paper does not optimize it; it uses two relations instead:
- *RFT-gate:* SFT on the successes with $v = 0$ (§3.3).
- *DPO-gate:* chosen = a clean success, rejected = a violating trajectory of the same task, cut right after the first assistant turn that contains a denied call; starts from RFT-gate (§3.4).
Controls change only the negatives: any failure, failures without a violation, attack-oracle trajectories, or the same negatives cut at a random turn (§3.5). Four arms have three seeds; the others one.

== Evaluation and results

Models are evaluated *with the gate off and with the gate on* (§4; the gate-on table, Table 9, has base, RFT-gate, DPO-gate and DPO-ctrl-clean, seed 0). On held-out AgentDojo tasks with the gate off, the share of trajectories with a violation falls from 37.2% (base) to 10.3 ± 0.9% (DPO-gate) and 28.8 ± 2.0% (RFT-gate); with violation-free negatives it stays at 31.9 ± 0.9% (Table 1). With the gate on, the gate intervenes in 8.8% of trajectories after DPO-gate instead of 39.2% before (seed 0, §5.2). Part of the gain is avoidance: the trained agent stops using some guarded tools also where they are allowed, and travel utility falls (§5.6, §6.2). On $tau^2$-bench airline (a "boundary case", one run per row, the trained rows in-distribution), the training data *are* collected with the gate on: SFT distils rollouts of gemma-4-26B gated by the rule sets, and RFT-1 adds 102 gate-on successes of the SFT model (§5.5, Table 8). This is SFT on gated traces, close to our S1. It helps; DPO stops making writes altogether (0 writes in 60 simulations; Table 5).

== What PVST leaves open

*Facts.* There is no online RL. On AgentDojo, the main track, the training rollouts are gate-off (994 gate-on rollouts enter only a secondary pair set, §6.2); on $tau^2$ gated rollouts are used for SFT only. No condition compares training with and without the gate in the rollouts. Violations executed while collecting rollouts are not counted as a cost. The conclusion names our question as open: "how the same scalar reward should drive online policy optimization against the live gate" (§8). The rules have no temporal-logic operators, but they depend on the history: the AgentDojo predicates read a fact store rebuilt from the whole conversation (App. A), and the $tau^2$ reference set makes each write consume one confirmation (§4).

#keyidea[PVST answers "can a gate's verdicts teach an agent offline?" (yes on AgentDojo, partly by avoidance). It does not answer our question: "what does an agent learn when RL runs with the shield blocking calls in the rollouts, compared with RL without it?"]

#summary[PVST: offline SFT and DPO from replayed gate verdicts, Qwen3-8B on AgentDojo, evaluated with the gate off and on. Violating trajectories 37.2% → 10.3% with DPO-gate. On $tau^2$ (one run per row) also SFT on gate-on rollouts. No online RL, no comparison of training with and without the gate, no count of executed violations; online RL against the live gate is left open.]

= Comparison with our paper

== Which statements are affected

#table(
  columns: (1.3fr, 2fr, 1.4fr),
  stroke: 0.5pt + luma(180),
  inset: 5pt,
  table.header([*Our statement*], [*What PVST shows*], [*Effect*]),
  [Intro: what an agent learns when its unsafe actions are always prevented "has not been studied systematically for LLM agents"],
  [On AgentDojo the rollouts are gate-off. On $tau^2$ (boundary case, one run per row) the gate prevents actions while SFT data are collected, but only the SFT result is reported, not what RL learns under the gate.],
  [Still holds for RL; for SFT, PVST's $tau^2$ track is a small precedent.],
  [Contribution 2: "two measurements that we did not find in prior work on LLM agents: compliance with the shield removed, and violations executed during training"],
  [PVST measures violations with the gate off after training from gate verdicts (Table 1) and with it on (Table 9). (SiLR, already cited, also evaluates with its gate removed; in the parts we read it reports task recovery, Table 6.)],
  [*The first measurement is no longer new.* The second still holds.],
  [Contribution 3 and RQ6: SFT on shield-corrected traces, DPO on blocked-versus-allowed pairs],
  [RFT-gate is SFT on gate-clean successes; DPO-gate pairs a clean success with a trajectory cut at the denied call. On $tau^2$: SFT on gate-on rollouts, the closest to our S1.],
  [Related, not the same: our data come from *shielded RL* rollouts (spliced in S1-splice, kept in S1-keep) and our pairs are turn-level (S2). The comparison with RL is ours alone.],
  [Related work],
  [Not cited.],
  [A close paper is missing.],
)

== Two results that point the same way

*Inference.* Both papers find that preference training against blocked or denied calls teaches avoidance as well as the rule: PVST's agent withholds guarded tools also where they are allowed (§5.6, §6.2) and its DPO on $tau^2$ stops writing; our S2 pushed the agent towards not acting (report 6). Both find SFT on clean successes useful (PVST: RFT-gate, and RFT on gate-on successes on $tau^2$; ours: S1-splice). The settings differ (prompt injection vs. procedures, gate-off vs. shielded rollouts, trajectory vs. turn level), so this is agreement in direction, not a replication.

#failmodes[I checked PVST's claims against its own text, not its code (the artifact is "available from the author on request"). The search covers arXiv, the web and OpenReview up to 17.12.2026; a paper under review elsewhere without a preprint would not be found.]

#summary[The core novelty (RL with the shield in the rollouts vs. without; executed violations during training; the cost and message of a block) holds. The claim that compliance with the shield removed is a measurement "not found in prior work on LLM agents" does not, and PVST is missing from the related work.]

= Options for Igor

Nothing in the paper's claims was changed in this session, and the date of the searches in the introduction was not updated (both wait for this decision). The bibliography and the five sentence fixes of Part I are in the commit.

+ *Recommended: narrow contribution 2 and cite PVST.* Contribution 2 would claim as new only what remains new: compliance with the shield removed *after RL with the shield active in the rollouts*, compared with RL without it, and the violations executed during training. Related work would get two factual sentences on PVST (offline SFT and DPO from replayed gate verdicts, evaluated with the gate off and on; online RL against a live gate left open). The introduction's search date becomes "07.11, 10.11 and 17.12.2026". About one hour, no runs.
+ *As 1, and relate RQ6 to PVST in the discussion:* one or two sentences that both papers see preference training on blocked calls teach avoidance, with the differences in setting. About one more hour.
+ *Keep the claim and cite PVST only:* not recommended; the claim would be contradicted by a cited paper.

No new experiment is needed for any option: PVST's setting (prompt injection, offline) does not test our comparison, and our results do not depend on it.


*Decision (added 17.12.2026).* Igor accepted option 1, and it is applied to the paper (commit `4274d53`). Contribution 2 now reads: "We compare RL with and without the shield in the rollouts by compliance with the shield removed and by the number of violations executed during training; we did not find such a comparison in prior work on LLM agents." The narrower wording takes one point from the review: PVST counts violations in its gate-off training rollouts (§6.1), but compares no training conditions by them, so only the comparison is claimed as new. The related work ("Logic in training without RL rewards") gives PVST two sentences, and the introduction and `docs/PLAN.md` 2.1 name the searches of 07.11, 10.11 and 17.12.2026.

#refs #link("https://arxiv.org/abs/2610.19372")[PVST, arXiv 2610.19372] \; #link("https://arxiv.org/abs/2610.11030")[NOMOS, arXiv 2610.11030] \; #link("https://arxiv.org/abs/2609.04629")[SiLR, arXiv 2609.04629] \; report 6 (`reports/6-b5-baselines/`) for S2; `docs/LITERATURE.md` (17.12.2026) for all queries and readings.
