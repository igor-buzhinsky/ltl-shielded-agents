# Literature reading log

Purpose: make sure that claims we use come from what papers actually say (docs/PLAN.md, 6.2).
One entry per paper. "Level" is one of: **full** (whole text read), **partial** (named sections
read), **abstract** (abstract only), **secondary** (only a summary by someone else).

Only papers at level *full* or *partial* may support a number or a design decision in the paper.

| Paper | Level | Date | What we use from it | Where in the paper |
|---|---|---|---|---|
| Elkoussy, Perez. AgentLTL (arXiv 2607.02599) | full | 06–07.11.2026 | Reward 0.5C+0.25Acc+0.25Rdist; Qwen3-4B LoRA r=8, TRL GRPO, N=16; +38.5 pp accuracy on held-out splits; harness modes; harness not active in training; ~317 GPU-h on DGX Spark; limitations | Sec. 3.4, 4.2–4.3, 5, Limitations, App. E |
| Xiao, Nuzzo. ContrAgent (arXiv 2609.18128) | partial (method, results, limitations via HTML) | 07.11.2026 | A/G contracts in arithmetic LTLf → DFA; block / redirect / escalate; SOPBench 90/98 vs 64/94 vs 24/98; τ²-bench joint⁴ table; no training; future work: reward machines | Results tables |
| Alshiekh et al. Safe RL via shielding (AAAI 2018) | partial (ar5iv HTML) | 07.11.2026 | Preemptive vs post-posed; punishment vs no-punishment updates; shield kept after training; results per domain | Sec. on shields, experiments |
| Huang, Ontañón. Invalid action masking (FLAIRS 2022) | partial (Table 2, masking removed) | 07.11.2026 | Masking-removed returns 33.5/25.9/17.3/17.4 vs 40; penalty fails on larger maps | Table 2 |
| Carr et al. Shielding under partial observability (AAAI 2023) | secondary | 07.11.2026 | Gradual shield removal: 27/5 vs 1867/502 violations — **must be verified in full text (B1)** | — |
| Ahmed et al. Pseudo-semantic loss (NeurIPS 2023) | abstract | 07.11.2026 | Method idea only | — |
| Barres et al. τ²-bench (arXiv 2506.07982) | abstract + secondary | 07.11.2026 | Dual control; simulator error rates (secondary — **verify in B1**) | — |

To read in full during B1: Carr et al. 2023; τ²-bench; AgentSpec; TRL GRPO docs and source for
multi-turn rollouts; Jansen et al. 2020 (probabilistic shields); Ahmed et al. 2023 (if S3).
