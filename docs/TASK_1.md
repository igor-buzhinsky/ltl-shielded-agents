# Task 1: Initialize the project and create roadmap

1. Create documents
    * Create `docs/PLAN.md` with our research idea, research questions to be investigated, and our constraints.
        * Let's assume that the project should be completed within one month.
        * Do not split outcomes by weeks, instead extract blocks spanning up to several days.
        * Add section(s) with context and our constraints. Let's assume that the main goal of the project is research.
        * Since the project will involve the use of agents (Claude Code Opus 5.5) for research, include reasonable guardrails, including but not limited to:
            * Subagent runs to review code changes and intermediate experimental results.
            * Making sure that key results from literature are interpreted correctly, in particular with reading full texts, not only abstracts, for important papers.
            * Creation of reports for Igor. `shield-in-the-loop-rl-prior-art` is a good example - you might want to specify how to create guidelines how to create these reports so that future sessions would create similar outcomes. Let's use typst and cetz for such reports.
            * Letting Igor know if something he suggests isn't really a good idea.
        * Is it a good idea to use PyTorch Lightning for our project? Record your proposal on the framework(s) we should use.
    * In `docs/paper`, create a paper draft in latex. Let's draft only an abstract, an introduction and related work. Add plan steps to gradually revise the text with what was done and results of experiments.
    * I will review your drafts and suggest corrections.
2. Repository initialization
    * Move the earlier idea documents out of the way.
    * Initialize Python 3.12, poetry, black, ruff, pyrefly. Typing shouldn't be strict, but you should normally create code with type hints. Normally, all functions should have docstrings. Simple language should be preferred.
    * Create `AGENTS.md`, `CLAUDE.md` (link `AGENTS.md`) and `README.md` with relevant content.
    * Create a stub of a training script, let it do nothing.
3. Misc
    * The project should have a clear stage when we move to cloud compute. As much as possible should be done on the laptop. It is not run 24/7 and needs to be put to sleep mode occasionally, so longer GPU experiments should be planned as overnight runs to avoid wasting too much work. 
    * Cloud runs will be done on spot GPUs on GCP, ideally with submissions to cheaper regions. Runs should checkpoint to GCS and resume automatically (we can assume that the resume monitor will run on this laptop). There's a particular tool I wanted to try, https://rrun.041.io/ - but let me know if it is not a good fit.
    * What should we use for experiment visualization? Open solutions such as ClearML or Weights & Biases might have a free tier that would be enough for this project. Investigate. Otherwise we'll use TensorBoard (and there should be an automatic procedure that copies logs from remote to local).
