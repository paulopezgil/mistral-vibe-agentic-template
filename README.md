# Mistral Vibe Configuration

A drop-in `.vibe/` folder for Mistral Vibe 3.2.x. Put it in a project and you get Planner, Builder and Explore agents, four skills, and a guard hook. There is nothing else to install or run.

## Install

```bash
cd my-project
git submodule add https://github.com/paulopezgil/mistral-vibe-config .vibe
# or: cp -r path/to/mistral-vibe-config .vibe
```

Requirements on the machine: `vibe` 3.2+, `git`, `jq` (used by the hooks), and `gh` (authenticated) for issues and PRs.

Vibe only loads a project's `.vibe/` from a **trusted folder**; it asks the first time you start it in the project.

## Use

```bash
vibe --agent planner "Plan issue #123"
# Explore subagents search the code; the plan lands in docs/plans/123-<slug>.md.
# Review it. When you approve:

vibe --agent builder "Implement issue #123"
# Creates feat/123-<slug> from origin/dev, works test-first, commits,
# and opens a PR into dev. You review and merge.
```

You can also switch agents inside one session with `/agent planner` and `/agent builder`; the guard picks up the switch on the next turn.

## What's inside

```
agents/        planner.toml, builder.toml, explore.toml
prompts/       system prompts (system_prompt_id -> prompts/<id>.md)
skills/        each: SKILL.md + references/ (+ scripts/)
  git/         branching, commits, PRs, hotfixes, releases
    scripts/   start-branch.sh, open-feature-pr.sh (run by the builder)
  backend/     API contracts, errors, auth, observability
  database/    migrations, queries, Postgres rules
  frontend/    components, state, accessibility
hooks/         session-agent.sh, pre-tool-guard.sh, lib/guard.sh
hooks.toml     hook registration
config.toml    outside_workdir = "deny", enable_auto_approve = false
```

## Agents

| Agent | Writes | Shell | Notes |
|---|---|---|---|
| Planner | `docs/plans/`, `docs/adr/` only | read-only allowlist, every command asks (`[tools.bash] permission = "ask"`) | never creates branches or writes code |
| Builder | anywhere in the repo except `.vibe/`, `.github/`; nothing while on `main`/`dev` | all, except `git merge`, `gh pr merge`, force pushes, pushes to `main`/`dev` | creates its own branch with `start-branch.sh` |
| Explore | nothing | none | subagent; `read_file` and `grep` only, no skills; answers with `path:line` |

All agents use the default model.

## Guard

`hooks.toml` registers three hooks:
- `session-agent` (`pre_agent`, `session_end`) records which agent each session is running, because `pre_tool` payloads carry no agent name.
- `pre-tool-guard` (`pre_tool`, `strict = true`) applies the planner and builder rules above to `bash`, `process_start`, `write_file` and `edit`. Other agents (e.g. `default`) are not restricted by it.

The guard is an early warning, not a security boundary: shell-command matching can be bypassed. See [hooks/README.md](hooks/README.md).

## Set up GitHub once (by hand)

The real control is branch protection, which an agent must not be able to change. In the repository settings, protect `main` and `dev`: require a pull request with one approval and passing CI, and block force pushes and deletions. Give agents a token without merge or admin rights.

## Workflow

```mermaid
flowchart LR
  I["Issue with<br/>acceptance criteria"] --> P["Planner<br/>+ Explore"]
  P -->|plan| G1{"human approves plan"}
  G1 --> B["Builder<br/>branch + test-first"]
  B -->|PR + evidence| G2{"CI + human merge"}
  G2 --> D[("dev")]
  D -->|release PR| G3{"human merge to main"}
  G3 --> M[("main, tagged")]
```

Docs: https://docs.mistral.ai/vibe/code/cli/agents
