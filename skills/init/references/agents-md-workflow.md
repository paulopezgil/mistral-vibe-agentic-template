<!-- Managed by .vibe/skills/init: edit .vibe/skills/init/references/agents-md-workflow.md and rerun init.sh. Changes made here are overwritten. -->
## Workflow

This project uses the agents in `.vibe/`: `vibe --agent planner`, `vibe --agent builder`.

**Flow:** GitHub issue → **Planner** (with **Explore** subagents) writes a plan → a human approves the plan → **Builder** implements it on a branch and opens a PR into `dev` → a human reviews and merges.

**One issue = one branch = one plan.**
- Plans: `docs/plans/<issue>-<slug>.md`. The Builder commits the plan first on its branch.
- Decisions: `docs/adr/`.

**Branches and commits**
- `feat/<issue>-<slug>` or `fix/<issue>-<slug>` from `dev`; `hotfix/<issue>-<slug>` from `main`. Slug: kebab-case, at most 5 words. Create the branch with `.vibe/skills/git/scripts/start-branch.sh`.
- Conventional Commits: `<type>(<scope>): <subject>`. A breaking change needs a `!` and an ADR.
- PR titles are a Conventional Commit ending in `(#<issue>)`. Open PRs with `.vibe/skills/git/scripts/open-feature-pr.sh`.

**Merging:** agents never merge, never push to `main` or `dev`, and never force-push. Only humans merge.

**Skills:** load the skill for the work before starting; it is not always loaded automatically.

| Work | Skill |
|---|---|
| Branches, commits, PRs, hotfixes, releases | `git` |
| API endpoints, OpenAPI, errors, auth, logging | `backend` |
| Schema, migrations, queries | `database` |
| UI components, state, accessibility | `frontend` |
| Writing code or fixing bugs (test-first, debugging, proof of done) | `dev-loop` |
