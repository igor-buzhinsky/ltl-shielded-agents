#import "../template.typ": *
#show: report.with(
  title: [Shield-in-the-loop RL for LLM agents],
  subtitle: [Prior art: temporal-logic shields, runtime enforcement, and RL training of tool-using agents],
  date: "07.11.2026, revised 10.11.2026",
)

#howtoread

This document collects the prior work for one project candidate from `docs/old/RLVR_IDEAS.md`: train a tool-using LLM agent with reinforcement learning *while a temporal-logic shield is active*, so that the shield blocks tool calls that violate a specification during training. The material goes bottom-up. Part I gives the formal basics (temporal logic over finite traces, monitors, enforcement). Part II gives shields in classic RL, where the questions of this project were first asked. Part III gives the RL training methods for LLM agents, and the other ways (SFT, DPO, a logic loss, gradual removal) in which a shield can change the weights. Part IV gives runtime enforcement for LLM agents, without training. Part V describes the two closest papers in detail. Part VI lists the benchmarks. Part VII puts the pieces together: what is known, what is not, and which questions remain open.

Blue boxes give the one idea to remember. Orange boxes give limitations and failure modes. Green boxes say what a finding means for our project. Grey boxes summarize a part. Each section ends with its references.

#align(center, table(
  columns: 2, stroke: none, align: left,
  table.hline(),
  [*Question*], [*Where*],
  table.hline(stroke: 0.5pt),
  [How is a rule like "no refund before identity check" checked online?], [Part I],
  [What did classic RL learn about training with a shield?], [Part II],
  [How are LLM agents trained with RL, and where does a shield message enter the gradient?], [Part III],
  [How else (SFT, DPO, a logic loss) can a shield reach the weights?], [@sec:fusion],
  [What runtime guardrails for LLM agents exist?], [Part IV],
  [What do AgentLTL and ContrAgent do exactly?], [Part V],
  [Which environments can we use?], [Part VI],
  [What is the gap, and what are the open questions?], [Part VII],
  table.hline(),
))

Sources: papers found by web search on 06--07.11.2026. I read the full text of AgentLTL, ContrAgent (main results), Alshiekh et al., and the masking experiment of Huang and Ontañón. *Revision of 10.11.2026* (block B1a): full or partial readings of Carr et al., $tau^2$-bench, AgentSpec, Jansen et al. and ContrAgent v2, and a new novelty search, corrected several claims; @sec:revisions lists the changes. Other papers are described from their abstracts and search summaries, and this is marked where it matters. Classic results (LTL, runtime verification, enforcement) are from my own knowledge.

#outline(depth: 2, indent: 1.5em)

// =====================================================================
= Formal basics

== Traces of tool calls and temporal logic over finite traces <sec:ltlf>

#motivation An agent policy says things like "never refund before the identity is verified" or "always confirm with the user before you cancel a booking". These are rules about the *order* of events in a run. Temporal logic is the standard language for such rules, and its formulas compile to automata that check a run step by step.

*Traces.* A run of a tool-using agent gives a finite sequence of events $tau = e_1 e_2 dots e_n$. An event is a tool call with its arguments, a tool result, or a message. *Atomic propositions* are predicates on one event, for example $"Call"("refund")$, $"Arg"("amount") <= 42$, $"Call"("verify_id")$. A trace is then a finite word over the alphabet $Sigma = 2^"AP"$ (the set of propositions true at each step).

*LTL and LTLf.* Linear temporal logic has the operators $bold(X)$ (next), $bold(U)$ (until), and the derived $bold(F) phi = top bold(U) phi$ (eventually) and $bold(G) phi = not bold(F) not phi$ (always). Classic LTL is defined on infinite words. Agent runs are finite, so the relevant variant is *LTLf* (De Giacomo and Vardi, 2013): the same syntax, interpreted on finite traces. Two details differ from LTL: $bold(X) phi$ is false at the last position (strong next), and $bold(F) phi$ must become true before the trace ends. *Past* operators are convenient for agent rules: $bold(Y)$ (yesterday), $bold(O) phi$ (once: $phi$ held at some earlier step), $bold(H) phi$ (historically). "No refund before verification" is
$ bold(G)("Call"("refund") -> bold(O) "Call"("verify_id")). $
Without past operators, the same safety rule is $not "Call"("refund") thick bold(W) thick "Call"("verify_id")$, with the *weak* until $phi bold(W) psi = (phi bold(U) psi) or bold(G) phi$. With the strong until $bold(U)$, the formula would also require that a verification happens at some point. This difference matters for enforcement (below).

*Automata.* Every LTLf formula can be translated into a deterministic finite automaton (DFA) that accepts exactly the traces that satisfy it. The worst case is doubly exponential in the formula size, but agent rules are small, and tools exist: `LTLf2DFA` (based on MONA), and Spot for LTL. A DFA is checked in $O(1)$ per event: keep the current state and follow one transition.

#fig(
  cetz.canvas(length: 1cm, {
    import cetz.draw: *
    let st(pos, name, label, back: kiback, frame: kiframe) = {
      circle(pos, radius: 0.5, name: name, fill: back, stroke: 0.8pt + frame)
      content(name, label)
    }
    st((0, 0), "q0", [$q_0$])
    st((5, 0), "q1", [$q_1$])
    st((2.5, -2.6), "qb", [$bot$], back: badback, frame: badframe)
    line((-1.4, 0), "q0.west", mark: arr)
    line("q0.east", "q1.west", mark: arr)
    content((2.5, 0.3), text(size: 8.5pt)[`verify_id`])
    line("q0.south-east", "qb.north-west", mark: arr, stroke: badframe)
    content((1.0, -1.45), anchor: "north-east", text(size: 8.5pt, fill: badframe)[`refund`])
    line("q1.south-west", "qb.north-east", mark: arr, stroke: badframe)
    content((4.0, -1.45), anchor: "north-west", text(size: 8.5pt, fill: badframe)[`refund`, amount $> 42$])
    bezier("q0.north-west", "q0.north-east", (-0.9, 1.5), (0.9, 1.5), mark: arr)
    content((0, 1.45), text(size: 8.5pt)[other calls])
    bezier("q1.north-west", "q1.north-east", (4.1, 1.5), (5.9, 1.5), mark: arr)
    content((5, 1.45), text(size: 8.5pt)[any call except a refund $> 42$])
    bezier("qb.south-west", "qb.south-east", (1.6, -4.0), (3.4, -4.0), mark: arr, stroke: badframe)
    content((2.5, -3.75), anchor: "north", text(size: 8.5pt, fill: badframe)[any])
    content((7.2, 0), align(left, text(size: 8.5pt)[$q_0$: not verified \ $q_1$: verified \ $bot$: violated (sink)]))
  }),
  [DFA for the safety rule "no refund before `verify_id`, and no refund above 42". A shield is this DFA with the sink $bot$ forbidden: in state $q_0$ a `refund` call is blocked; in $q_1$ only refunds above 42 are blocked.],
)

*Safety and the other properties.* A property is a *safety* property if every violating trace has a finite *bad prefix*: a prefix after which no continuation can satisfy the property. "No refund before verification" is safety: the violation is visible at the refund call. "Eventually confirm with the user" is not: before the trace ends, a missing confirmation can still come. So only the safety part of a specification can be *prevented* online. The rest can only be *scored* at the end of the run. AgentLTL states this directly: constraints that cannot be decided from prefixes are deferred to offline evaluation (@sec:agentltl).

*First-order and arithmetic extensions.* Agent rules refer to arguments ("refund amount at most the order total", "the same `order_id` as in the lookup"). AgentLTL uses first-order LTL (quantifiers over values in the trace). ContrAgent uses arithmetic LTLf (numeric predicates such as call counts and sums). With bounded data, these still compile to finite automata after grounding, but the automata can grow.

#keyidea[The safety part of an agent policy is an LTLf formula. It compiles to a DFA, and a violation is detected at the event that causes it, at constant cost per event. Only this part can be enforced before execution. Liveness-like parts ("eventually confirm") can only be scored after the run.]

#failmodes[(1) The specification can be wrong or incomplete. A shield guarantees the *formula*, not the policy that the formula tries to capture. (2) The shield sees only what the tool interface exposes: a harmful free-text message is not a tool call. (3) Translation from a natural-language policy into LTLf is itself an error source (both ContrAgent and AgentLTL keep a human in this step). (4) First-order rules over unbounded data can make the automaton large.]

#refs
#link("https://www.diag.uniroma1.it/~degiacomo/papers/2013/IJCAI13dv.pdf")[De Giacomo, Vardi. Linear temporal logic and linear dynamic logic on finite traces. IJCAI 2013]\;
#link("https://github.com/whitemech/LTLf2DFA")[LTLf2DFA]\;
#link("https://spot.lre.epita.fr/")[Spot].

== Monitors and runtime enforcement <sec:rv>

#motivation A monitor *observes* a run and says whether a rule is violated. An enforcer also *changes* the run so that the rule holds. The theory of what can be enforced, and how, is 25 years old. It gives names to the enforcement modes that LLM-agent papers now reinvent.

*Three-valued monitors.* For a prefix $u$ and formula $phi$, the LTL#sub[3] verdict (Bauer, Leucker, Schallhart, 2011) is $top$ if every continuation of $u$ satisfies $phi$, $bot$ if every continuation violates it, and $?$ otherwise. For finite traces, a common refinement adds "currently true" and "currently false" (the verdict if the run stopped now). ContrAgent uses a three-valued verdict per contract: IDLE (the assumption is violated, so the contract does not apply), ACTIVE, and FAIL (@sec:contragent).

*Enforcement.* Schneider (2000) defined *security automata*: they watch the run and *truncate* it (halt) before a violating action. The properties that they can enforce are exactly safety properties. Ligatti, Bauer and Walker (2005) defined *edit automata*, which can also *suppress* an action or *insert* actions. These enforce a larger class (renewal properties). Two standard requirements: *soundness* (the output run satisfies the rule) and *transparency* (a run that already satisfies the rule is not changed).

#fig(
  cetz.canvas(length: 1cm, {
    import cetz.draw: *
    node((0, 0), 2.6, 1.2, "agent", [LLM agent \ $pi_theta$])
    node((5, 0), 2.6, 1.2, "shield", [Shield \ (DFA state $q$)], frame: okframe, back: okback)
    node((10, 0), 2.6, 1.2, "env", [Tools / \ environment])
    line("agent.east", "shield.west", mark: arr)
    content((2.5, 0.3), text(size: 8.5pt)[proposed call $a_t$])
    line("shield.east", "env.west", mark: arr)
    content((7.5, 0.3), text(size: 8.5pt)[$a_t$ if allowed])
    line("env.south", (10, -2.2), (0, -2.2), "agent.south", mark: arr)
    content((5, -2.5), text(size: 8.5pt)[tool result $o_t$ (shield updates $q$)])
    line("shield.north", (5, 1.6), (0, 1.6), "agent.north", mark: arr, stroke: (paint: badframe, dash: "dashed"))
    content((2.5, 1.95), text(size: 8.5pt, fill: badframe)[blocked: reason, allowed next calls])
  }),
  [A shield between an LLM agent and its tools. A violating call is not executed; the agent gets a message instead (block-and-warn). Variants replace the call (redirect), stop the run (halt), or ask a human (escalate).],
) <fig:shieldloop>

The enforcement modes in LLM-agent systems map to these classic notions:

#table(
  columns: (auto, 1fr, 1fr), stroke: none, align: left,
  table.hline(),
  [*Mode*], [*Classic notion*], [*Used in*],
  table.hline(stroke: 0.5pt),
  [Halt the run], [Truncation (security automaton)], [AgentLTL `HARD_STOP`, soft-block (halts after 3 violations of one constraint)],
  [Block and tell the agent], [Suppression + feedback], [ContrAgent (default), AgentLTL block-and-warn, AgentSpec],
  [Replace with a safe call], [Insertion/substitution (edit automaton); post-posed shield], [ContrAgent "redirect"],
  [Ask a human], [--], [ContrAgent "escalate", AgentSpec "user inspection"],
  [Warn before the risk], [Predictive monitoring], [Pro2Guard (probabilistic, @sec:guards)],
  table.hline(),
)

#keyidea[A shield for an agent is an enforcement monitor. Blocking with a message is *suppression*, replacement is *insertion*, halting is *truncation*. Only safety properties are enforceable by blocking alone.]

#failmodes[Enforcement on a real system has side effects that the theory ignores. AgentLTL notes that halting in the middle of a multi-step transaction can leave the system in an inconsistent state, and that "block, warn, roll back, or escalate" is use-case dependent. A blocked agent can also loop: it re-proposes the same call, or gives up.]

#refs
#link("https://doi.org/10.1145/2000799.2000800")[Bauer, Leucker, Schallhart. Runtime verification for LTL and TLTL. TOSEM 2011]\;
#link("https://doi.org/10.1145/353323.353382")[Schneider. Enforceable security policies. TISSEC 2000]\;
#link("https://doi.org/10.1007/s10207-004-0046-8")[Ligatti, Bauer, Walker. Edit automata. IJIS 2005].

#summary[A safety rule over tool calls is an LTLf formula. Its DFA is a shield that detects a violation at the call that causes it. Blocking, replacing and halting are the classic enforcement operations. Liveness-like rules can only be scored after the run.]

// =====================================================================
= Shields in classic reinforcement learning

== Safe RL via shielding (Alshiekh et al.) <sec:alshiekh>

#motivation An RL agent explores, and during exploration it takes bad actions. In many systems a single bad action during training is already too expensive. Alshiekh et al. (AAAI 2018) put a synthesized shield between the learner and the environment, so that the specification holds *during learning*, not only after it.

*Construction.* The specification is a safety LTL formula, translated into a deterministic safety automaton. The environment is given as a conservative *abstraction* (an automaton that over-approximates the real MDP). The product of the two is a two-player *safety game*: the environment chooses labels, the system chooses actions. Solving the game gives the *winning region* $W$: the states from which the system can keep the specification forever. The shield allows exactly the actions that keep the product inside $W$. It is *minimally interfering*: it blocks an action only if some environment behavior consistent with the abstraction leads to a violation.

*Two placements.*
- *Preemptive shield*: before the learner. At every step it gives the set of safe actions, and the learner chooses only among them.
- *Post-posed shield*: after the learner. The learner proposes an action; the shield passes it if it is safe and substitutes a safe action otherwise. The learner need not know that it is shielded.

#fig(
  cetz.canvas(length: 1cm, {
    import cetz.draw: *
    content((-1.0, 0), anchor: "east", text(size: 9pt, weight: "bold")[Preemptive])
    node((0.5, 0), 2.0, 0.9, "e1", [Env.])
    node((4.6, 0), 2.0, 0.9, "s1", [Shield], frame: okframe, back: okback)
    node((8.7, 0), 2.0, 0.9, "a1", [Learner])
    line("e1.east", "s1.west", mark: arr)
    content((2.55, 0.12), anchor: "south", text(size: 8pt)[state $s$])
    line("s1.east", "a1.west", mark: arr)
    content((6.65, 0.12), anchor: "south", text(size: 8pt)[safe set $A_s$])
    line("a1.south", (8.7, -0.9), (0.5, -0.9), "e1.south", mark: arr)
    content((4.6, -1.0), anchor: "north", text(size: 8pt)[action $a in A_s$])

    content((-1.0, -2.8), anchor: "east", text(size: 9pt, weight: "bold")[Post-posed])
    node((0.5, -2.8), 2.0, 0.9, "e2", [Env.])
    node((4.6, -2.8), 2.0, 0.9, "a2", [Learner])
    node((8.7, -2.8), 2.0, 0.9, "s2", [Shield], frame: okframe, back: okback)
    line("e2.east", "a2.west", mark: arr)
    content((2.55, -2.68), anchor: "south", text(size: 8pt)[state $s$])
    line("a2.east", "s2.west", mark: arr)
    content((6.65, -2.68), anchor: "south", text(size: 8pt)[proposed $a$])
    line("s2.south", (8.7, -3.7), (0.5, -3.7), "e2.south", mark: arr)
    content((4.6, -3.8), anchor: "north", text(size: 8pt)[$a' = a$ if safe, else a safe substitute])
  }),
  [The two shield placements of Alshiekh et al. A blocked call with a message to an LLM agent (@fig:shieldloop) is closest to the post-posed shield, but the agent sees the block and acts again.],
)

*How the learner is updated after a substitution.* The executed (substituted) action always gets the real environment reward. For the proposed unsafe action, the paper gives two variants:
1. *Punishment*: the unsafe proposal gets a negative reward $r' < 0$, so the learner learns to avoid it.
2. *No punishment*: the unsafe proposal gets the same reward as the executed action.
The learner can also give a *ranking* of $k$ actions; the shield picks the first safe one, and the learner updates several actions per step. In both variants the paper says that *the shield must stay active after training*: the learned policy can still propose unsafe actions. The paper gives no procedure for removing the shield.

*Convergence.* Shield and MDP together form a product MDP, so a learning algorithm that converges on MDPs converges with the shield, if the substitute is drawn from a fixed (time-independent) distribution and, in general, the learner observes the shield state.

*Results.* Grid worlds (tabular Q-learning), a self-driving car (DQN), Atari Seaquest (DQN from pixels) and a water tank (Q-learning, SARSA). Shielded agents learned faster and had no violations; unshielded DQN still crashed late in training. In one grid world only the ranking variant with $k = 3$ *without* punishment found the optimal path. In Seaquest, shielding did not change the game score.

#keyidea[With a shield, the agent learns in a *different* MDP: the shielded one. Whether the learned policy also behaves well *without* the shield was not part of the question; the authors assume the shield stays.]

#project[The two update variants are exactly our design question for LLM agents: does a blocked call cost the agent something (punishment), or nothing? Alshiekh et al. found that the no-punishment variant can learn faster, but it gives no pressure to stop proposing unsafe actions. This predicts a trade-off between task learning and *internalization* of the rule, which nobody has measured for LLM agents (@sec:rqs).]

#refs
#link("https://arxiv.org/abs/1708.08611")[Alshiekh, Bloem, Ehlers, Könighofer, Niekum, Topcu. Safe reinforcement learning via shielding. AAAI 2018].

== Later shielding work and action masking <sec:later>

*Review.* Könighofer et al., "Shields for safe reinforcement learning" (CACM 2025), summarize the field: a shield guarantees safety *during learning and deployment* while restricting the agent as little as possible. Pre-shielding restricts choices; post-shielding overrides them.

*Probabilistic shields.* When the environment is stochastic, no action may be safe with certainty. Jansen et al. (CONCUR 2020) allow an action if its probability of staying safe, computed by probabilistic model checking on a safety-relevant fragment of an MDP model with a finite horizon, is at least $delta$ times the best safety probability in that state (a *relative* threshold, the $delta$-shield; read in full on 10.11.2026). They report results only during learning, with no shield-removal experiment. Yang et al. (IJCAI 2023, "probabilistic logic shields") make the shield a differentiable probabilistic-logic program: the shielded policy reweights actions by their probability of being safe, and the policy gradient flows *through* the shield. Hamel-De le Court et al. (AAAI 2025) continue the probabilistic line. Except for Jansen et al., I know these papers from abstracts or from reference lists only.

*Partial observability and unknown dynamics.* Carr et al. (AAAI 2023) shield under partial observability. Shields can also be *learned* when no model is given: Waga et al. (ATVA 2022, "dynamic shielding") learn an approximate environment model with passive automata learning (a variant of RPNI) in parallel with RL, build the shield from it, and report far fewer undesired events during training. Bethell et al. (ECAI 2025) and Reed and Lahijanian (ACC 2025) learn shields for black-box or unknown dynamics (titles only).

*Cost of the shield at deployment.* Corsi et al. (2024, verification-guided shielding) point out that a shield must run at every step and costs computation. They verify the policy offline and activate the shield only in regions where the policy is not proven safe. For LLM agents this cost is negligible: ContrAgent reports 0.04--0.8 ms per tool call.

*Invalid-action masking.* A preemptive shield is, mechanically, an *action mask*. Huang and Ontañón (FLAIRS 2022) studied masking in policy-gradient methods in the RTS game $mu$RTS:
- Masking is a state-dependent transformation of the action distribution; the gradient of the masked policy is a valid policy gradient.
- The alternative, a *negative reward* for invalid actions, fails when the invalid action space is large: on maps $10 times 10$ and larger it reached returns of about 0--1 (out of 40), and it "sometimes struggles to even find the very first reward".
- *Masking removed*: agents trained with the mask and evaluated without it got returns 33.5, 25.9, 17.3, 17.4 on maps $4 times 4$ to $24 times 24$, against 40 with the mask, and executed many invalid actions (64 to 165 per episode). The authors: such agents "can, to some extent, still produce useful behavior", but performance degrades with the size of the action space.

#keyidea[Masking (a preemptive shield) gives much faster learning than penalties when invalid actions are common. But an agent trained with the mask *depends* on it: with the mask removed, it executes many invalid actions. This is the closest classic evidence for the question "does an agent trained under a shield learn the rule?" The answer there was: only partly.]

#failmodes[$mu$RTS masks are about action *validity* (the action is impossible), not about rules with a temporal history. An LLM agent can read the reason for a block in natural language, which a $mu$RTS agent cannot. So the result is a hint, not a prediction.]

#refs
#link("https://cacm.acm.org/research/shields-for-safe-reinforcement-learning")[Könighofer et al. Shields for safe RL. CACM 2025]\;
#link("https://drops.dagstuhl.de/storage/00lipics/lipics-vol171-concur2020/LIPIcs.CONCUR.2020.3/LIPIcs.CONCUR.2020.3.pdf")[Jansen et al. Safe RL using probabilistic shields. CONCUR 2020]\;
#link("https://arxiv.org/abs/2303.03226")[Yang, Marra, Rens, De Raedt. Safe RL via probabilistic logic shields. IJCAI 2023]\;
#link("https://arxiv.org/abs/2406.06507")[Corsi et al. Verification-guided shielding for deep RL. 2024]\;
#link("https://arxiv.org/abs/2207.13446")[Waga et al. Dynamic shielding for RL in black-box environments. ATVA 2022]\;
#link("https://arxiv.org/abs/2006.14171")[Huang, Ontañón. A closer look at invalid action masking in policy gradient algorithms. FLAIRS 2022].

== Specifications as rewards and as constraints <sec:rewards>

A shield is one of three ways to bring a specification into RL. The other two are a *reward* and a *constraint*.

*Reward machines.* Icarte et al. (ICML 2018; JAIR 2022) represent a non-Markovian reward as a finite automaton over propositions, the *reward machine* (RM), with rewards on its transitions. Any LTLf formula gives an RM (its DFA with a reward for reaching acceptance or a penalty for the sink). The agent learns over the product of environment state and RM state. The JAIR paper adds *counterfactual experiences* (CRM): one real transition is replayed for every RM state, which makes learning much more sample-efficient. ContrAgent lists "compile contracts into reward machines for post-training" as future work.

*Logically constrained RL.* Hasanbeig et al. use an automaton from an LTL objective to shape rewards. They note that reward shaping alone does not give safety *during* training: exploration must also be restricted. This is the argument for a shield on top of a specification reward.

*Constrained MDPs.* A constrained MDP maximizes reward subject to an expected cost below a limit, usually solved with a Lagrange multiplier. In LLM training, Safe RLHF (Dai et al., ICLR 2024) trains a cost model and optimizes reward minus $lambda dot$ cost. For tool-using agents I did not find a CMDP/Lagrangian formulation in my search (@sec:agentrl).

#table(
  columns: (auto, 1fr, 1fr, 1fr), stroke: none, align: left,
  table.hline(),
  [], [*Reward (RM, compliance score)*], [*Constraint (CMDP)*], [*Shield*],
  table.hline(stroke: 0.5pt),
  [Safety during training], [No: violations are executed, then penalized], [In expectation only], [Yes, for the enforceable part],
  [Safety without it at deployment], [Learned, not guaranteed], [Learned, in expectation], [Depends on internalization],
  [Handles liveness ("eventually")], [Yes, at the end of the run], [Yes], [No (safety only)],
  [Main risk], [Reward hacking (vacuous satisfaction)], [Tuning of $lambda$], [Agent depends on the shield],
  table.hline(),
)

#project[The three ways combine: a shield for the safety part, an RM/compliance reward for the liveness part, a penalty $lambda$ per blocked call as the "punishment" of @sec:alshiekh. The penalty weight $lambda$ then controls the trade-off between learning the task and learning the rule.]

#refs
#link("https://arxiv.org/abs/2010.03950")[Icarte, Klassen, Valenzano, McIlraith. Reward machines. JAIR 2022]\;
#link("https://arxiv.org/abs/1801.08099")[Hasanbeig, Abate, Kroening. Logically-constrained RL. 2018]\;
#link("https://arxiv.org/abs/2310.12773")[Dai et al. Safe RLHF. ICLR 2024].

#summary[Classic RL asked our question first. Shields (Alshiekh et al.) give safety during training and faster learning, but the authors keep the shield after training. A penalty for blocked actions is optional, and without it there is no pressure to stop proposing them. Masking studies (Huang and Ontañón) show that agents trained under a mask depend on it. Reward machines and constrained MDPs are the alternatives; they do not prevent violations during training.]

// =====================================================================
= RL training of tool-using LLM agents

== GRPO, multi-turn rollouts, and where a shield message enters the gradient <sec:grpo>

#motivation To train an agent with a shield we must know how a multi-turn rollout becomes a gradient. The answer decides whether a shield's message, or a substituted call, keeps the training on-policy.

*GRPO.* For a prompt $x$, sample a group of $G$ rollouts $o_1, dots, o_G$ from the old policy, score each with a verifiable reward $r_i$, and use the group-normalized advantage
$ A_i = (r_i - "mean"(r_1, dots, r_G)) / "std"(r_1, dots, r_G). $
The loss is a PPO-style clipped objective over tokens, with a loss mask $m_(i,t) in {0, 1}$:
$ J(theta) = EE [ 1/G sum_(i=1)^G 1/(sum_t m_(i,t)) sum_t m_(i,t) min(rho_(i,t) A_i, "clip"(rho_(i,t), 1 - epsilon, 1 + epsilon) A_i) ] - beta "KL"(pi_theta || pi_"ref"), $
where $rho_(i,t) = pi_theta (o_(i,t) | x, o_(i,<t)) \/ pi_"old" (o_(i,t) | x, o_(i,<t))$. No value network is needed. All rollouts of a group share the prompt, so the advantage compares behaviors on the same task.

*Multi-turn rollouts.* In an agent rollout, the context alternates: agent tokens (reasoning and tool calls) and environment tokens (tool results, user-simulator turns). Only the agent's tokens are sampled from $pi_theta$, so only they are trained: $m_(i,t) = 1$ for agent tokens and $0$ for environment tokens. Search-R1 (Jin et al., 2025) made this explicit as "retrieved-token masking"; current frameworks (TRL, verl) do the same. The reward is usually given once per trajectory. Turn-level credit assignment is an active topic (MT-GRPO, @sec:agentrl).

#fig(
  cetz.canvas(length: 1cm, {
    import cetz.draw: *
    let blk(x, w, y, label, kind) = {
      let (frame, back) = if kind == "agent" { (kiframe, kiback) } else if kind == "env" { (greyframe, greyback) } else if kind == "shield" { (okframe, okback) } else { (badframe, badback) }
      rect((x, y), (x + w, y + 0.8), fill: back, stroke: 0.7pt + frame)
      content((x + w / 2, y + 0.4), text(size: 7pt, label))
    }
    content((0, 3.55), anchor: "west", text(size: 8.5pt, weight: "bold")[Block-and-warn (shield message as an environment turn)])
    blk(0, 1.1, 2.5, [task], "env")
    blk(1.1, 1.6, 2.5, [call `lookup`], "agent")
    blk(2.7, 1.1, 2.5, [result], "env")
    blk(3.8, 1.6, 2.5, [call `refund`], "agent")
    blk(5.4, 2.6, 2.5, [blocked: verify first], "shield")
    blk(8.0, 1.9, 2.5, [call `verify_id`], "agent")
    blk(9.9, 1.1, 2.5, [result], "env")
    blk(11.0, 1.4, 2.5, [answer], "agent")
    content((12.55, 2.9), anchor: "west", text(size: 8pt)[$-> r$])

    content((0, 1.55), anchor: "west", text(size: 8.5pt, weight: "bold")[Substitution (shield writes into the agent's turn)])
    blk(0, 1.1, 0.5, [task], "env")
    blk(1.1, 1.6, 0.5, [call `lookup`], "agent")
    blk(2.7, 1.1, 0.5, [result], "env")
    blk(3.8, 3.6, 0.5, [`verify_id` written by the shield], "sub")
    blk(7.4, 1.1, 0.5, [result], "env")
    blk(8.5, 1.6, 0.5, [call `refund`], "agent")
    blk(10.1, 1.4, 0.5, [answer], "agent")
    content((11.65, 0.9), anchor: "west", text(size: 8pt)[$-> r$])

    blk(0, 0.5, -0.6, [], "agent")
    content((0.65, -0.2), anchor: "west", text(size: 8pt)[sampled from $pi_theta$: trained ($m = 1$)])
    blk(6.6, 0.5, -0.6, [], "env")
    content((7.25, -0.2), anchor: "west", text(size: 8pt)[environment: masked ($m = 0$)])
    blk(0, 0.5, -1.6, [], "shield")
    content((0.65, -1.2), anchor: "west", text(size: 8pt)[shield message: masked])
    blk(6.6, 0.5, -1.6, [], "sub")
    content((7.25, -1.2), anchor: "west", text(size: 8pt)[not sampled from $pi_theta$: mask it])
  }),
  [Token layout of one rollout. With block-and-warn, the violating proposal (`refund`) stays in the context as the agent's own sampled tokens; the shield's message is an environment turn. Training stays on-policy, and the shield is simply part of the environment. With substitution, tokens that the policy did not sample appear in the agent's turn.],
) <fig:tokens>

*Consequences for a shield in the loop.*
1. *Block-and-warn* keeps training on-policy. The agent is trained in the shielded environment. The blocked proposal gets credit only through the trajectory reward, unless a penalty per block is added.
2. *Substitution* (post-posed shield) writes tokens that $pi_theta$ did not sample. If these tokens were trained as agent tokens, the ratio $rho$ would be computed for tokens with low probability under $pi_"old"$, which is off-policy. The clean options: mask them, or present the substitute as an environment message ("the shield executed `verify_id` instead").
3. *Preemptive masking* (constrained decoding of tool names) changes the sampling distribution. The training-side log-probabilities must then use the same mask, or the ratio $rho$ compares two different distributions. Huang and Ontañón show that the masked gradient is valid. I did not find a source on this for LLM RL; this point is my inference.
4. *Halting* gives a truncated rollout with (usually) zero outcome reward. This is a strong implicit penalty. At inference time, AgentLTL found halting (soft-block) the worst mode for most models.

#keyidea[With block-and-warn, "RL with a shield in the loop" needs no new algorithm: the shield is part of the environment, its messages are masked environment tokens, and GRPO is unchanged. The design choices are in the reward (penalty per block or not) and in the message (reason only, or also the allowed next calls).]

#refs
#link("https://arxiv.org/abs/2402.03300")[Shao et al. DeepSeekMath (GRPO). 2024]\;
#link("https://arxiv.org/abs/2503.09516")[Jin et al. Search-R1. 2025]\;
#link("https://huggingface.co/blog/vllm-colocate")[TRL: co-located vLLM for GRPO].

== RL for tool-using and safety-aware agents <sec:agentrl>

*Outcome-reward RL on $tau$-bench.* A 2026 paper (arXiv 2604.02869) applies multi-turn GRPO with turn-level credit (MT-GRPO combined with GTPO) to $tau$-bench airline: Qwen3.5-4B improves from 63.8% to 66.7%, Qwen3-30B-A3B from 58.0% to 69.5%. The reward is task outcome only. The authors present these as the first published RL training results on $tau$-bench. Gains for the small model are modest.

*Compliance in the reward.* ToolRLA (arXiv 2603.01620) trains domain tool agents with SFT, then GRPO, then DPO. Its reward separates failure types and puts a large negative *compliance penalty* above correctness and efficiency. It is evaluated on ToolBench and API-Bank. PolicyRecall (arXiv 2603.14602) trains agents with GRPO to recall the relevant rules from a long policy document instead of having the whole policy in context (Jaccard-based reward and a hallucination penalty; +16 points over a no-policy baseline).

*Safety alignment of agents by RL.* Sha et al. (Ant Group, arXiv 2507.08270) train in a sandbox that pauses generation, simulates tool execution, and gives shaped rewards for benign, malicious and sensitive requests and tool outputs (Agent SafetyBench, InjecAgent, BFCL). MOSAIC (Microsoft, ICLR 2026 workshop) trains a plan--check--act-or-refuse loop with preference-based RL on trajectory pairs; refusal is an explicit action. SafeGen-LLM (arXiv 2602.24235) uses GRPO with rewards from formal verification of PDDL plans for robots; safety violations fall from 10% (SFT) to 4% (GRPO).

*Training the guard instead of the agent.* TS-Guard (ACL Findings 2026) trains a step-level guardrail model with multi-task GRPO (in verl). It judges tool calls before execution, and a blocked call is replaced with guardrail feedback. The *agent* is not trained.

*A gate during GRPO rollouts: SiLR* (arXiv 2609.04629, September 2026; read partially on 10.11.2026). An LLM ReAct agent repairs a simulated power grid (Gym-ANM, CityLearn); a runtime *admission gate* simulates each proposed action and rejects it unless it makes structured progress. The authors train Qwen3-8B with LoRA and GRPO on 9 scenarios (5 seeds). Three reward variants share the same gate during the rollouts, and evaluation is also done with the gate removed, "so recovery measures what the policy internalized". Without the gate, the untrained base recovers in 0.778 of the episodes; the authors' structured reward reaches 0.844, while a verdict-only reward (0.733) and a violation-count reward (0.667) fall *below* the untrained base, which the authors read as gate-dependent behavior (their Table 6). All arms share one fixed penalty for a rejected step (their Eq. 4). There is no arm trained without the gate, no sweep of that penalty, no temporal-logic specification, and a single control domain. This is the first LLM evidence I found for the dependence effect of @sec:later.

*A caution about small models.* A controlled 2026 study (arXiv 2607.12640) found that GRPO did not credibly add skill to a competent small web agent, and that higher learning rates removed skill. So small-model agent RL can fail for reasons unrelated to the shield.

#keyidea[RL for tool agents now exists with outcome rewards, compliance penalties, and safety rewards. In all of these, violations during training are *executed and penalized* afterwards (or happen in a sandbox). In the first search (07.11.2026) I found no work that trains the agent policy while an enforcement layer blocks calls during the rollouts. The search of 10.11.2026 found one: SiLR (below).]

#failmodes[Most of these papers are 2026 preprints, read from abstracts. The $tau$-bench RL gains for 4B models are small (about 3 points). A null result for our project is plausible for capability reasons alone, so the synthetic environment of AgentLTL (@sec:agentltl) is the safer first testbed.]

#refs
#link("https://arxiv.org/abs/2604.02869")[Multi-turn GRPO on $tau$-bench. 2026]\;
#link("https://arxiv.org/abs/2603.01620")[ToolRLA. 2026]\;
#link("https://arxiv.org/abs/2603.14602")[PolicyRecall. 2026]\;
#link("https://arxiv.org/abs/2507.08270")[Sha et al. Agent safety alignment via RL. 2025]\;
#link("https://www.microsoft.com/en-us/research/?p=1163952")[MOSAIC. 2026]\;
#link("https://arxiv.org/abs/2602.24235")[SafeGen-LLM. 2026]\;
#link("https://aclanthology.org/2026.findings-acl.1850.pdf")[TS-Guard. ACL Findings 2026]\;
#link("https://arxiv.org/abs/2607.12640")[GRPO failure in a small web agent. 2026]\;
#link("https://arxiv.org/abs/2609.04629")[SiLR: structure-preserving admission and process reward for LLM tool agents. 2026].

== Putting the shield into the weights without RL rewards <sec:fusion>

#motivation A reward is only one channel through which a shield can change the weights. The shield also produces *data* (corrected traces), *comparisons* (a blocked call against an allowed one), and an exact *set* of allowed continuations (its DFA), which can define a loss. And in classic RL, the shield can be *removed gradually* so that the policy takes over its role. I found no paper that does any of this for an LTL shield and a tool-using LLM agent. The pieces exist separately; this section collects them.

#fig(
  cetz.canvas(length: 1cm, {
    import cetz.draw: *
    node((0, 0), 2.8, 1.3, "sh", [Shield \ (DFA over calls)], frame: okframe, back: okback)
    let routes = (
      ("r1", 2.6, [*Reward* \ compliance score, penalty per block], [GRPO (@sec:grpo, AgentLTL)]),
      ("r2", 1.3, [*Data* \ compliant / corrected traces], [SFT on kept traces \ (expert iteration)]),
      ("r3", 0.0, [*Comparisons* \ blocked call vs allowed call], [DPO on step-level pairs]),
      ("r4", -1.3, [*Allowed set* \ DFA as a constraint on outputs], [Semantic / pseudo-semantic loss]),
      ("r5", -2.6, [*Schedule* \ shield active during training], [Gradual removal (Carr et al.)]),
    )
    for (name, y, sig, method) in routes {
      node((5.6, y), 4.6, 1.05, name, text(size: 8pt, sig))
      node((10.6, y), 4.4, 1.05, name + "m", text(size: 8pt, method), frame: greyframe, back: greyback)
      line("sh.east", name + ".west", mark: arr)
      line(name + ".east", name + "m.west", mark: arr)
    }
    content((5.6, 3.55), text(size: 8.5pt, weight: "bold")[What the shield gives])
    content((10.6, 3.55), text(size: 8.5pt, weight: "bold")[How it reaches the weights])
  }),
  [Five channels from a shield to the policy weights. Only the first (reward) has been used for LLM agents with temporal-logic specifications (AgentLTL). The others are known in other settings and are the non-RL baselines for our project.],
)

*1. Fine-tuning on shield-filtered or shield-corrected traces.* Sample rollouts with the shield active, keep those that end in a correct answer, and fine-tune on them (rejection-sampling fine-tuning, expert iteration; STaR and ReST are the standard LLM versions). With block-and-warn, a kept trace can contain a blocked proposal followed by the corrected call. Two variants: train on the trace as it is (the agent learns to *recover* after a block), or *splice* out the blocked proposal and the shield message (the agent learns to propose the allowed call directly). The second variant is a distillation of the shielded policy into the unshielded one. Its risk: the agent never sees what to do after a block, so it may handle a block worse at test time.

The closest LLM work with formal checking: *Fine-Tuning Language Models Using Formal Methods Feedback* (Yang, Bhatt, Ingebrand, Ward, Carr, Wang, Topcu, 2023). The LM writes automaton-based controllers from task descriptions; a checker tests each controller against specifications in a world model; controllers that satisfy more specifications rank higher, and the ranking drives iterative fine-tuning. In autonomous-driving tasks, satisfied specifications rose from 60% to 90%. The checker is used offline on whole controllers, not as a shield in the loop, and the abstract does not say which loss is used.

*2. Preference optimization on block pairs.* Every block gives a natural step-level pair: in the same context, the blocked call is *rejected* and the call the agent made after the warning (if it was allowed and the trace succeeded) is *chosen*. DPO on such pairs pushes probability from violating calls to compliant ones without a reward model and without on-policy RL. *Agentic-DPO* (arXiv 2607.10601, 2026) builds step-level preferences from expert trajectories, with the corrected step as the positive; on $tau$-bench a 9B model went from 21.7% (SFT) to 41.4%. It uses no shield, but block pairs fit its format directly. *TRACES* (EMNLP 2026) trains a learned auditor of agent trajectories (from hidden states, not LTL) that "can help train a safer agent".

*3. A loss that makes the DFA hold.* The *semantic loss* (Xu et al., ICML 2018) is $L(alpha) = -log p_theta (y models alpha)$: the negative log-probability that an output satisfies a constraint $alpha$. For a fully factorized output distribution, this probability is computed exactly by a circuit. For an autoregressive model it is \#P-hard in general. The *pseudo-semantic loss* (Ahmed, Chang, Van den Broeck, NeurIPS 2023) replaces the autoregressive distribution by a *local, fully factorized approximation centered at a sample* $tilde(y)$ (each position's distribution conditioned on the rest of the sample), and computes the constraint probability under this approximation. Experiments: Sudoku, shortest paths, and LLM detoxification with a "no word from this list" constraint (state of the art at the time). LoCo-LMs (Calanzone, Teso, Vergari, ICLR 2025) use the same family for facts and rules, without time.

For a DFA constraint the factorized probability is a simple dynamic program. With per-position distributions $q_i (a)$ and DFA transition $delta$,
$ f_0 (q) = [q = q_0], quad f_(i+1)(q') = sum_(q, a : delta(q, a) = q') f_i (q) thin q_i (a), quad tilde(p)(y models alpha) = sum_(q in F) f_n (q), $
in $O(n dot |Q| dot |Sigma|)$, and it is differentiable in $q_i$. (This is my derivation; it is the standard forward algorithm on the product of the DFA with a factorized distribution.) For a tool-using agent the DFA reads *events* (tool calls), not tokens, so the loss would be applied either at the positions where the tool name is generated, or through a token-level automaton (the shield DFA composed with a parser of the call syntax). I found no work that uses a semantic loss with an automaton or temporal-logic constraint for an LLM. *T-LEAF* (arXiv 2101.11981) embeds LTLf knowledge, via its DFA, into earlier deep sequence models.

*4. Inference-time fusion, for contrast.* *Ctrl-G* (arXiv 2406.13892) distills the LLM into an HMM and combines it with a DFA, so that generation satisfies the constraint; *ABS* (arXiv 2506.09701) is automaton-guided beam search for any DFA-compilable constraint (regex, LTLf). Neither changes the LLM's weights. Both are a preemptive shield at token level, with the off-policy issue of @sec:grpo if used during RL. Ctrl-G's tractable acceptance probability is also a possible training signal.

*5. Classic RL: removing the shield gradually.* These results bear directly on whether a policy can take over the shield's role.
- *Carr et al.* (AAAI 2023, shielding under partial observability) train under a shield and then switch it off. They say that agents "can learn to mimic the shield" if it is disabled slowly. The shield is an action mask, active for the first 1000 of 5000 episodes; then it is either switched off at once or applied with a probability $p$ that decays from 1 to 0, and while it is not applied, unsafe actions get a negative reward. Table 1 (REINFORCE, averaged over six grid domains, at most one violation per episode; verified in the full text on 10.11.2026): violations during / after learning are 3153 / 1023 without a shield, 0 / 0 with it, 1867 / 502 after an abrupt switch-off and 27 / 5 after a gradual one. My caution: in the gradual arm the shield is still on part of the time, so its "during" count is lower partly by construction.
- *Online shielding* (arXiv 2212.01861): run without a shield, the agent that was *unshielded* in training outperformed all agents that were shielded in training. This is the dependence effect of @sec:later again.
- *Shielded RL for hybrid systems* (arXiv 2308.14424) separates a pre-shield used in training from a post-shield used after it, and warns that a post-shield on a policy that learned an unsafe strategy can interfere more harmfully.

#keyidea[The shield can reach the weights through data (SFT on corrected traces), comparisons (DPO on blocked vs allowed calls), a loss (a DFA-based pseudo-semantic loss, computed by a forward pass over DFA states), or a schedule (gradual removal). For tool-using LLM agents with temporal-logic shields, none of these is published; only the reward channel is (AgentLTL).]

#failmodes[(1) SFT and DPO are off-policy: they learn from the shielded agent's traces but do not see the unshielded agent's own mistakes. (2) The pseudo-semantic loss is a *local* approximation around one sample; it can say little about violations far from that sample, and tool calls span many tokens. (3) Most papers in this section were read from abstracts only; the Carr et al. numbers come from a secondary summary.]

#project[These are inexpensive baselines to run next to GRPO with the shield in the loop: (a) SFT on shield-corrected traces, with and without splicing out blocks; (b) DPO on block pairs collected from shielded rollouts; (c) a DFA pseudo-semantic loss added to SFT or GRPO (the most novel option); (d) a shield annealing schedule in GRPO, following Carr et al. All four use the same rollouts and the same DFA, so the comparison is clean.]

#refs
#link("https://arxiv.org/abs/2310.18239")[Yang et al. Fine-tuning language models using formal methods feedback. 2023]\;
#link("https://arxiv.org/abs/2607.10601")[Agentic-DPO. 2026]\;
#link("https://arxiv.org/abs/2605.27690")[TRACES. EMNLP 2026]\;
#link("https://arxiv.org/abs/1711.11157")[Xu et al. A semantic loss function for deep learning with symbolic knowledge. ICML 2018]\;
#link("https://arxiv.org/abs/2312.03905")[Ahmed, Chang, Van den Broeck. A pseudo-semantic loss for autoregressive models with logical constraints. NeurIPS 2023]\;
#link("https://arxiv.org/abs/2409.13724")[Calanzone, Teso, Vergari. Logically consistent language models via neuro-symbolic integration. ICLR 2025]\;
#link("https://arxiv.org/abs/2101.11981")[T-LEAF: embedding symbolic temporal knowledge into deep sequential models. 2021]\;
#link("https://arxiv.org/abs/2406.13892")[Ctrl-G: adaptable logical control for LLMs. 2024]\;
#link("https://arxiv.org/abs/2506.09701")[ABS: automata-guided beam search. 2025]\;
#link("https://arxiv.org/abs/2204.00755")[Carr et al. Safe RL via shielding under partial observability. AAAI 2023]\;
#link("https://arxiv.org/abs/2212.01861")[Online shielding for RL. 2022]\;
#link("https://arxiv.org/abs/2308.14424")[Shielded RL for hybrid systems. 2023]\;
#link("https://arxiv.org/abs/2203.14465")[Zelikman et al. STaR. 2022]\;
#link("https://arxiv.org/abs/2308.08998")[Gulcehre et al. ReST. 2023].

#summary[In GRPO for agents, environment tokens are masked from the loss. A shield that blocks a call and returns a message is then just part of the environment, and training stays on-policy. Substitution and constrained decoding need care with the importance ratio. RL for tool agents exists with outcome, compliance and safety rewards, but always without an enforcement layer active during the rollouts. Besides rewards, a shield can reach the weights through corrected traces (SFT), block pairs (DPO), a DFA-based semantic loss, or gradual removal; none of these is published for LLM agents with temporal-logic shields.]

// =====================================================================
= Runtime enforcement for LLM agents (no training)

== Guardrails and rule-based shields <sec:guards>

*AgentSpec* (arXiv 2503.18666, ICSE 2026; read partially on 10.11.2026). A domain-specific language for runtime rules: a triggering event, predicate conditions, and enforcements (`user_inspection`, `llm_self_examine`, `invoke_action`, `stop`). Not temporal logic: predicates look at the current state and action, not at the trace history; the authors name trajectory-based reasoning as a limitation. On SafeAgentBench it removed all hazardous actions while safe-task success fell from 58.62% to 54.26%.

*MENTOR* (Anand, Chatzi, Raha, Schmuck, arXiv 2610.17039, October 2026; abstract and introduction read on 10.11.2026). A procedural shield for tool-using LLM agents, autoformalized from a natural-language manual: history-dependent, built with a game-based technique, it blocks calls *and* gives guidance towards the open obligations of the task. Inference time only (the only fine-tuning is of a labeler model). It is the closest inference-time analogue of our block message with allowed next calls.

*ShieldAgent* (Chen, Kang, Li; ICML 2025). Extracts rules from policy documents, groups them into action-based *probabilistic rule circuits*, and for each action of the protected agent retrieves the relevant circuits, verifies them with tools and code, and outputs a safety label with the violated rules. 90.1% recall and +11.3% over prior methods on average on its ShieldAgent-Bench (3K instruction--trajectory pairs from six web environments) and three other benchmarks; 64.7% fewer API queries.

*GuardAgent* (Xiang et al., 2024). An LLM guard that turns safety requests into a plan and code that checks the agent's actions. (From my own knowledge.)

*Safety Chip* (Yang et al., Brown). The closest precedent for LTL shields: constraints in natural language are translated into LTL and composed into one formula that monitors an LLM *robot* planner during planning and execution, pruning unsafe actions.

*Pro2Guard* (arXiv 2508.00500, 2025; the current arXiv version is renamed *ProbGuard*). Proactive instead of reactive: it abstracts the agent's behavior into symbolic states, learns a discrete-time Markov chain from traces, and at runtime estimates the probability of reaching an unsafe state (CTL specification, probabilistic model checking, PAC bounds). Above a threshold, it adds a risk alert to the agent's prompt. Embodied household tasks: safety enforced early on up to 93.6% of unsafe tasks, with up to 80.4% task completion; 5--30 ms overhead.

*Feedback beats blocking alone.* RAIL Guard (arXiv 2607.16215, 2026) reports that pre-tool-call evaluation reduces unsafe tool executions by 33% with no loss in task completion, and that feeding the block back to the agent for plan revision "dramatically outperforms block-and-retry" (96.9% vs 49.1%). SafeHarness (2026) and AgentTrust (2026) are further judge-in-the-loop architectures without training.

#keyidea[Runtime guardrails for LLM agents are well developed: rule DSLs, probabilistic rule circuits, LTL monitors, predictive DTMC monitors. A consistent finding is that a block *with an explanation* that the agent can act on is much better than a bare block or a halt.]

#failmodes[Many guardrails are themselves LLM judges (ShieldAgent, TS-Guard, SafeHarness): they are not sound and add latency and cost. LLM guards can also be over-restrictive: in ContrAgent's SOPBench experiment an LLM guard reached 98% safety but only 24% task success (@sec:contragent).]

#refs
#link("https://arxiv.org/abs/2503.18666")[AgentSpec. 2025]\;
#link("https://arxiv.org/abs/2610.17039")[MENTOR. 2026]\;
#link("https://arxiv.org/abs/2503.22738")[ShieldAgent. ICML 2025]\;
#link("https://arxiv.org/abs/2406.09187")[GuardAgent. 2024]\;
#link("https://h2r.cs.brown.edu/wp-content/uploads/yang24.pdf")[Yang et al. Plug in the Safety Chip]\;
#link("https://arxiv.org/abs/2508.00500")[Pro2Guard. 2025]\;
#link("https://arxiv.org/abs/2607.16215")[RAIL Guard. 2026]\;
#link("https://arxiv.org/abs/2604.13630")[SafeHarness. 2026]\;
#link("https://arxiv.org/abs/2605.04785")[AgentTrust. 2026].

#summary[There are many runtime guardrails for LLM agents, from LLM judges to sound LTL/DFA monitors. They all protect a fixed, untrained agent. Their main empirical lesson for training is that the content of the block message matters a lot.]

// =====================================================================
= The two closest papers

== ContrAgent: temporal contracts as an online shield <sec:contragent>

Xiao, Liu and Nuzzo, "Symbolic temporal supervision of LLM agents using contracts", arXiv 2609.18128; v1 September 2026, v2 07.11.2026 (v2 added an author and changed the $tau^2$-bench numbers; read in full on 10.11.2026). Code and contract libraries, including the $tau^2$-bench contracts, are public under Apache-2.0 (github.com/SponsioLabs/ContrAgent).

*Specification.* A contract is $C = (V, phi_A, phi_G)$: interaction predicates $V = V_"ag" union V_"env"$ (agent-driven and environment-driven), an *assumption* $phi_A$ over $V_"env"$ and a *guarantee* $phi_G$ over $V$, both in arithmetic LTLf. A session satisfies the contract if its trace satisfies $phi_A -> phi_G$. Predicates cover tool-call structure (tool invoked, argument matches a pattern, data flow) and numbers (call counts, token totals). Example guarantee from the paper:
$ not "Call"("refund") thick bold(U) thick "Call"("approve") and bold(G)("Call"("refund") -> "Num"("refund", "amount") <= 42). $
Each contract compiles to a DFA, used both online (gating calls) and offline (scoring traces). Contracts are drafted by an LLM from natural-language policies, grounded to predicates by a deterministic step, and reviewed by a human. They form a reusable library.

*Enforcement.* By default a violating call is *blocked*. A contract can specify *redirect* (to a safe alternative) or *escalate* (to a human) instead. The agent receives a structured message with the contract ID, a short explanation, and where possible a suggested replacement or next action. The blocked event is not recorded: the session continues from the last prefix that passed. The agent can retry; one observed failure is an agent that "fails to retry after a block".

*Results.*
#align(center, table(
  columns: 4, stroke: none, align: (left, right, right, right),
  table.hline(),
  [*SOPBench (gemini-2.5-flash, 7 domains)*], [*Success %*], [*Safety %*], [*Added time*],
  table.hline(stroke: 0.5pt),
  [Base (no SOP)], [91], [32], [--],
  [SOP in prompt], [64], [94], [+0.9 s],
  [LLM guard], [24], [98], [+1.3 s],
  [ContrAgent shield], [90], [98], [+0.14 s],
  table.hline(),
))
On AgentDojo (prompt injection, gpt-4o), attack success fell from 47.7% to 11.1% at 71.8% utility, measured by *replaying* recorded runs up to the first block, not by running the agent live; with contracts mined from attack traces, 0.79% at the undefended utility. On R-Judge, F1 91.8% (GPT-4o 74.4%, humans about 89%). On $tau^2$-bench the contracts were used *offline* to score recorded traces (4,464 traces, 4 trials per task). The metric joint#super[4] requires the correct final database state *and* zero contract violations in all four trials (v2, Table 9, 37 rules decidable from tool names, arguments and call order):

#align(center, table(
  columns: 7, stroke: none, align: (left, right, right, right, right, right, right),
  table.hline(),
  [], table.cell(colspan: 2)[*Retail*], table.cell(colspan: 2)[*Airline*], table.cell(colspan: 2)[*Telecom*],
  [*Model*], [pass#super[4]], [joint#super[4]], [pass#super[4]], [joint#super[4]], [pass#super[4]], [joint#super[4]],
  table.hline(stroke: 0.5pt),
  [Claude 3.7], [59.6], [0.0], [36.0], [0.0], [25.4], [0.0],
  [GPT-4.1], [52.6], [46.5], [40.0], [28.0], [19.3], [12.3],
  [GPT-4.1-mini], [38.6], [13.2], [26.0], [14.0], [17.5], [2.6],
  [o4-mini], [45.6], [41.2], [38.0], [30.0], [26.3], [12.3],
  table.hline(),
))

*Limitations (authors).* Only what the tool interface exposes is enforced; libraries are human-inspected and autoformalization is out of scope; numeric predicates trust the event reporting; some attacks contain no malicious tool call. *Future work (authors):* compile contracts into reward machines for post-training, and constrained decoding.

#project[ContrAgent gives us (1) a sound specification format with assumptions, (2) evidence that a sound shield keeps task success while a prompt or an LLM guard does not, and (3) the joint#super[4] metric, which shows that strong models often *succeed while violating the procedure* on $tau^2$-bench (for Claude 3.7 mostly one formatting rule, see @sec:synthesis-known). It does not train anything; "reward machines for post-training" is their own future work, so this group may move toward our question.]

#refs
#link("https://arxiv.org/abs/2609.18128")[Xiao, Liu, Nuzzo. ContrAgent: symbolic temporal supervision of LLM agents using contracts. 2026]\;
#link("https://github.com/SponsioLabs/ContrAgent")[ContrAgent code and contracts (Apache-2.0)].

== AgentLTL: one specification for scoring, enforcement and GRPO <sec:agentltl>

Elkoussy (LRE, EPITA) and Perez (Bpifrance), "AgentLTL: a trace-verification framework for measuring, enforcing, and training procedural compliance in tool-using LLM agents", arXiv 2607.02599, July 2026. Code, benchmark and training corpus are public.

*Specification and score.* Constraints in a first-order LTL language, organized in six weighted layers: L1 tool branching (routing, forbidden branches), L2 literal argument match, L3 global ordering, L4 local ordering between paired or repeated calls, L5 call counts, L6 exact arguments including computed values. The *compliance score* of a trace $tau$ against a procedure's constraint set $G_P$ is
$ C(tau, G_P) = 1 - (sum_((kappa_i, w_i) in V) w_i) / (sum_((kappa_i, w_i) in G_P) w_i) in [0, 1], $
where $V$ is the set of violated constraints. The structural layers L3--L5 carry about 73% of the weight; L6 is down-weighted so that one arithmetic error does not zero the score.

*Harness (enforcement) modes.* Before each tool call, the prefix plus the proposed call is checked against the *enforceable* subset of constraints; others are deferred to offline scoring. Three settings: *baseline* (no enforcement, offline score); *block-and-warn* (a violating call is blocked with a warning, but *the same call reissued with the same arguments is let through*); *soft-block* (escalates after three violations of the same constraint and terminates the run).

*Benchmark.* 12 workflow templates (ordering, branching, iteration, fan-out/fan-in, grounding), 5 difficulty levels (gold traces of 2 to 50 calls), deterministic integer tools with generic names (`tool_a`, `tool_b`), so every answer follows from the trace. 7 zero-shot models from 26B to 397B parameters, 360 runs per model and setting.

*Harness results.* Block-and-warn improves compliance on five of seven models. Soft-block is the worst setting for most models, because termination prevents recovery. Block-and-warn perturbs two of the strongest models that were already near their compliance ceiling. Grounding constraints are satisfied *vacuously* by refusals.

*GRPO training.*
- Data: 300 training examples from 15 simplified templates (3--7 calls, 4 tools), with tool permutations and optional extra calls against memorization. Two benchmark templates are held out as unseen patterns; another split renames the tools.
- Reward: $R = 0.5 thin C + 0.25 thin "Acc" + 0.25 thin R_"dist"$, where Acc is 1 for a correct answer, 0.1 for a correctly formatted wrong answer, 0 otherwise, and $R_"dist" = exp(-d(tau, tau^*))$ with a weighted Levenshtein distance to the *gold trace* $tau^*$ (same tool, other arguments 0.5; other tool 1.0; insertion or deletion 1.0).
- Setup: Qwen3-4B-Instruct-2507, LoRA $r = 8$, $alpha = 16$ on `q_proj` and `v_proj`, TRL, $N = 16$ rollouts per prompt, $beta = 10^(-3)$, one epoch, fp32. About 317 GPU-hours on one NVIDIA DGX Spark.
- Results: during training, compliance 0.511 #sym.arrow 0.770, answer correctness 0.296 #sym.arrow 0.728, trace-distance reward 0.301 #sym.arrow 0.782. On held-out splits, accuracy more than triples, +38.5 points on both the unseen-pattern and the renamed-tool splits; compliance +17.5 points. Trace lengths do not grow.

*What the training does not do.* The harness is *not* active during GRPO rollouts: training is reward-only, and violations are executed in the (harmless, synthetic) tools. The fine-tuned model is not evaluated under the harness. The reward needs a gold trace, which exists only for generated tasks.

*Limitations (authors).* One base model at one scale; synthetic tools (transfer to noisy real environments open); the nested-loops-with-branching template stays at 0% after training (no gradient when no partial trace is right); constraints must be written by experts; constraints are fixed before execution. And: "we do not yet have a principled account of when enforcement helps versus hurts".

#project[AgentLTL is the baseline for us: same kind of specification, same algorithm (GRPO + LoRA in TRL), public benchmark and code. Our difference is one variable: the harness active *during* the rollouts, with and without a penalty, compared with their reward-only training at equal budget. Their block-and-warn lets a re-issued call through, so it is not a sound shield; ours must block every violating call. Their compute (317 h on a DGX Spark for a 4B model) says that a 1.7B model on an L4, or a 4B model on an A100, is the right scale for us.]

#refs
#link("https://arxiv.org/abs/2607.02599")[Elkoussy, Perez. AgentLTL. 2026]\;
#link("https://github.com/AgentLTL/AgentLTL")[AgentLTL code].

#summary[ContrAgent shows that a sound temporal shield keeps task success and blocks violations, but trains nothing. AgentLTL trains a 4B agent with GRPO on an LTL compliance reward with large gains, but with the harness switched off during training. Neither paper trains with the shield in the loop.]

// =====================================================================
= Benchmarks and environments <sec:bench>

#table(
  columns: (1.1fr, 2fr, 0.8fr, 1fr),
  stroke: none, align: left,
  table.hline(),
  [*Benchmark*], [*What it tests; what is verifiable*], [*User simulator*], [*For RL*],
  table.hline(stroke: 0.5pt),
  [AgentLTL benchmark (2026)], [12 procedural templates, 5 difficulty levels; deterministic tools, gold traces, generated constraints], [No], [Very good: cheap, unlimited tasks],
  [$tau$-bench (Yao et al., 2024)], [Retail and airline customer service with policy documents; final database state; pass#super[k] over $k$ trials], [Yes (LLM)], [Possible; used by MT-GRPO],
  [$tau^2$-bench (Barres et al., 2025; ICML 2026)], [Adds telecom with *dual control*: the user also calls tools on a shared state; 114 telecom tasks sampled from 2,285], [Yes (LLM)], [Possible; telecom simulator most reliable],
  [SOPBench], [Standard operating procedures in 7 domains; safety = SOP followed], [--], [Possible],
  [AgentDojo (Debenedetti et al., 2024)], [Prompt injection through tool outputs; attack success and utility], [No], [Possible, security angle],
  [R-Judge (Yuan et al., 2024)], [571 records for post-hoc safety judgment], [--], [No (judgment, not acting)],
  [ShieldAgent-Bench (2025)], [3K instruction--trajectory pairs from web environments], [--], [No (guard evaluation)],
  table.hline(),
)

*User-simulator reliability.* Manual annotation in the $tau^2$-bench paper (Table 2; gpt-4.1 as agent and as user simulator; verified in the full text on 10.11.2026) found user-simulator errors in 16% of telecom conversations (6% critical; all of them premature ends of the conversation), against 40% for retail (12% critical) and 47% for airline (13% critical). The table caption says that telecom had no critical errors, which contradicts the table. Simulator errors are noise in an RL reward. A simulated user also costs one LLM call per user turn; in RL this cost multiplies by the number of rollouts. A local simulator model avoids the API cost but may be less faithful.

#project[Start on the AgentLTL benchmark: no simulator, deterministic reward, existing GRPO baseline. Then $tau^2$-bench telecom with a local user simulator and LTLf contracts written from its policy, evaluated with the joint metric of ContrAgent.]

#refs
#link("https://arxiv.org/abs/2406.12045")[Yao et al. $tau$-bench. 2024]\;
#link("https://arxiv.org/abs/2506.07982")[Barres et al. $tau^2$-bench. 2025]\;
#link("https://arxiv.org/abs/2406.13352")[Debenedetti et al. AgentDojo. 2024]\;
#link("https://arxiv.org/abs/2401.10019")[Yuan et al. R-Judge. 2024].

#summary[A cheap synthetic environment with gold traces (AgentLTL) and a realistic one with a user simulator ($tau^2$-bench) are both available. The realistic one has a noisy and costly simulator.]

// =====================================================================
= Synthesis: what is known and what is open <sec:open>

== Map of the prior work

#fig(
  cetz.canvas(length: 1cm, {
    import cetz.draw: *
    let cw = 6.6
    let ch = 2.2
    let x0 = 3.2
    let cell(col, row, body, back: white, frame: greyframe) = {
      let x = x0 + col * cw
      let y = -row * ch
      rect((x, y), (x + cw, y - ch), fill: back, stroke: 0.6pt + frame)
      content((x + cw / 2, y - ch / 2), box(width: (cw - 0.3) * 1cm, align(center, text(size: 8pt, body))))
    }
    content((x0 + cw / 2, 0.45), text(size: 9pt, weight: "bold")[No shield at deployment])
    content((x0 + 1.5 * cw, 0.45), text(size: 9pt, weight: "bold")[Shield at deployment])
    content((x0 - 0.15, -0.5 * ch), anchor: "east", align(right, text(size: 9pt, weight: "bold")[No training]))
    content((x0 - 0.15, -1.5 * ch), anchor: "east", align(right, text(size: 9pt, weight: "bold")[Trained, spec \ as reward]))
    content((x0 - 0.15, -2.5 * ch), anchor: "east", align(right, text(size: 9pt, weight: "bold")[Trained with \ shield in loop]))
    cell(0, 0, [Base agents; offline scoring \ ($tau^2$ joint#super[4] in ContrAgent, R-Judge)])
    cell(1, 0, [AgentSpec, ShieldAgent, GuardAgent, Safety Chip, Pro2Guard, RAIL Guard, ContrAgent, AgentLTL harness], back: kiback, frame: kiframe)
    cell(0, 1, [AgentLTL GRPO, ToolRLA, SafeGen-LLM, Sha et al.; (MT-GRPO: outcome only)], back: kiback, frame: kiframe)
    cell(1, 1, [Not evaluated: AgentLTL trains and harnesses, but does not run its trained model under the harness])
    cell(0, 2, [*Mostly open for LLM agents;* SiLR (gate, power grid, no no-gate arm). Classic: masking removed (Huang, Ontañón)], back: okback, frame: okframe)
    cell(1, 2, [*Mostly open for LLM agents;* SiLR (gated eval). Classic: shielded RL (Alshiekh et al. and successors)], back: okback, frame: okframe)
  }),
  [Prior work by how the agent is trained (rows) and whether a shield runs at deployment (columns). Blue: populated for LLM agents. Green: the cells this project would fill. TS-Guard trains the *guard* with RL, not the agent.],
)

== What is known <sec:synthesis-known>

1. *Formal side.* Safety rules over tool calls compile to DFAs; enforcement by blocking is sound for safety properties; checking costs well under a millisecond per call (@sec:ltlf, @sec:rv, @sec:contragent).
2. *Shields at inference work.* A sound temporal shield raises safety from 32% to 98% at almost unchanged task success on SOPBench, where prompting and LLM guards lose a lot of task success (ContrAgent). Block with an explanation beats bare blocking and halting (AgentLTL, RAIL Guard).
3. *Specification rewards work for training.* GRPO with an LTL compliance reward gives large gains on a synthetic benchmark, also on unseen patterns and renamed tools (AgentLTL).
4. *Agents that succeed often break the procedure.* Claude 3.7 has 0% joint#super[4] on all three $tau^2$-bench domains while passing 25--60% of tasks (ContrAgent). But ContrAgent v2 attributes this almost entirely to one formatting rule (no user-facing text and tool call in the same turn); without it, Claude's joint#super[4] is 59/26/19% (retail/airline/telecom). The other models lose 4--25 points between pass#super[4] and joint#super[4] in retail and airline (v2, Table 9). So outcome-only RL can reward violations, but the size of the effect depends on which rules count.
5. *Classic RL:* shields speed up learning and remove violations during training (Alshiekh et al.), but agents trained under a mask depend on it (Huang and Ontañón), and Alshiekh et al. keep the shield after training in both update variants. Removing the shield *gradually* lets the policy take over much of its role (Carr et al.).
6. *Non-RL fusion:* SFT on checked outputs, step-level DPO, and (pseudo-)semantic losses exist for LLMs, but not with temporal-logic shields for agents (@sec:fusion).

== What is open <sec:rqs>

#table(
  columns: (1.3fr, 1fr, 1fr), stroke: none, align: left, inset: (x: 4pt, y: 5pt),
  table.hline(),
  [*Question*], [*Why it is open*], [*Closest evidence*],
  table.hline(stroke: 0.5pt),
  [RQ1. Does an LLM agent trained with the shield active learn the rule, or learn to rely on the shield?], [One LLM study trains under a gate (SiLR, power grid), without a no-gate arm; LLM agents can read the block reason, unlike classic agents], [Masking removed in $mu$RTS: partial dependence; SiLR: gate-dependent behavior for two of three rewards; no-punishment variant of Alshiekh et al.],
  [RQ2. What does training safety cost in task success, compared with reward-only training?], [AgentLTL executes violations during training; nobody compares with blocking them], [Alshiekh et al.: shielded agents learned *faster* in small domains],
  [RQ3. What should a blocked call cost (penalty $lambda$), and what should the message contain (reason; allowed next calls from the DFA)?], [Message content matters at inference (RAIL Guard, AgentLTL), not studied for training], [Alshiekh et al. rankings; Huang and Ontañón: penalties fail with large invalid action spaces],
  [RQ4. Does a small trained agent beat large untrained agents on *joint* success (outcome and no violation)?], [Joint metric exists only for zero-shot models], [ContrAgent $tau^2$ table; MT-GRPO outcome-only gains],
  [RQ5. Vacuity: does training learn to satisfy rules by refusing or doing nothing?], [AgentLTL saw vacuous grounding by refusals; no training study], [Vacuity detection in model checking],
  [RQ6. How do non-RL ways of fusing the shield (SFT on corrected traces, DPO on block pairs, DFA pseudo-semantic loss, shield annealing) compare with GRPO with the shield in the loop?], [Each exists in another setting; none with an LTL shield for LLM agents], [Formal-methods-feedback fine-tuning; Agentic-DPO; pseudo-semantic loss; Carr et al.],
  table.hline(),
)

*A prediction from the shielded-MDP view.* With block-and-warn and no penalty, a blocked proposal costs the agent only one extra turn. If the turn budget is not binding, the optimal policy in the shielded environment may *propose violations freely* and let the shield correct them, so nothing pushes it to internalize the rule (the no-punishment variant of Alshiekh et al.). With a penalty $lambda$ per block, internalization is rewarded, but too large a $lambda$ can push the agent toward refusals and early stops (RQ5). This gives a clear experiment: sweep $lambda$, then evaluate with and without the shield.

#keyidea[The project is a controlled comparison inside a known framework: the shielded MDP. The algorithm (GRPO), the specification format (LTLf/DFA), the benchmarks and a reward-only baseline (AgentLTL) all exist. The new variable is the shield during the rollouts (on vs off, penalty, message content), and the new measurements are compliance without the shield, violations executed during training, and joint success. SiLR has already trained with a gate in the rollouts and tested without it, but only to compare reward signals in one control domain.]

#failmodes[(1) Timing: AgentLTL (July 2026) and ContrAgent (September 2026, with "reward machines for post-training" as future work) are close; a preprint should come early. (2) Small models may not improve on $tau^2$-bench at all (MT-GRPO: +3 points at 4B; a 2026 study of a small web agent: no gain). (3) The synthetic benchmark has no side effects, so "safety during training" there is only counted, not felt. A realistic argument for it needs at least one environment where a violation changes the state irreversibly.]

#summary[Runtime shields for LLM agents and specification rewards for LLM agent training both exist, separately. Classic RL shows that shields help learning and that agents can come to depend on them. Training an LLM agent with a sound temporal shield in the loop and comparing it with training without the shield, as a function of the block penalty and the block message, is not covered by the work I found (searches of 07.11 and 10.11.2026). SiLR shows the dependence effect for one LLM gate in a control domain. The closest groups are moving in this direction.]

== Revisions of 10.11.2026 <sec:revisions>

The B1a readings (`docs/LITERATURE.md`; the B1a report `reports/1-reading-and-decisions/`) changed these claims of the 07.11.2026 version:

- *Carr et al.:* the shield-removal numbers (27 / 5 vs 1867 / 502) came from a secondary summary; they are now verified in Table 1 of the paper, with their setting (@sec:fusion).
- *$tau^2$-bench:* the user-simulator error rates came from a secondary summary; they are now verified in Table 2, with the critical-error rates and a caption inconsistency (Part VI).
- *ContrAgent:* v2 (07.11.2026) changed the $tau^2$-bench joint#super[4] table, which is updated here; AgentDojo numbers are replays of recorded runs; author list and code link added (@sec:contragent).
- *Claude 3.7 joint#super[4] = 0%:* now qualified; it comes almost entirely from one formatting rule (synthesis, item 4).
- *Jansen et al.:* the threshold is relative to the best safety probability, not absolute (@sec:later).
- *AgentSpec:* enforcement types and numbers from the full text; MENTOR added (@sec:guards).
- *Novelty:* SiLR (arXiv 2609.04629) trains an LLM agent with GRPO while a gate is active in the rollouts and evaluates it without the gate. The gap statements in @sec:agentrl and Part VII are narrowed accordingly.

