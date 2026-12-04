# Mistral Vibe Configuration

A drop-in `.vibe/` folder for Mistral Vibe 3.2.x. Put it in a project and you get Planner, Builder and Explore agents, six skills, and a guard hook.

## Install

1. Copy this repository into the project as `.vibe/`:

   ```bash
   cd my-project
   git clone --depth 1 https://github.com/paulopezgil/mistral-vibe-agentic-template .vibe
   rm -rf .vibe/.git
   ```

2. Run `vibe` in the project root, with the default agent (no `--agent`). Vibe asks to trust the folder the first time; it only loads a project's `.vibe/` from a trusted folder.
3. Type `/init` (or say "run the init skill"). It creates `docs/plans/` and `docs/adr/`, adds `.vibe/logs/` and `.vibe/sessions/` to the project's `.gitignore`, and writes `AGENTS.md`: the workflow block, plus a `## Project` section with your commands, layout and stack, found by Explore subagents. It asks before running your tests, never commits, and lists the TODOs it couldn't confirm.

Review the changes and send them in through a pull request like any other change: `main` and `dev` are protected, so commit `.vibe/`, `AGENTS.md` and `docs/` on a branch (for example `chore/vibe-setup`, cut from `dev`) and open a PR into `dev`.

The setup reaches `main` with the next release. Until then, don't use Vibe's `--worktree`: it creates worktrees from the default branch (`main`), and a worktree without `.vibe/` has no agents and no guard. If you need it sooner, open a second PR with the same commit into `main`. Copy the folder rather than using a git submodule, because new worktrees don't check out submodules.

After updating `.vibe/`, run `/init` again: it refreshes the workflow block in `AGENTS.md` (between `<!-- vibe-template:start -->` and `<!-- vibe-template:end -->`) and updates the project section.

`init` only works with the default agent. The Planner can only write in `docs/plans/` and `docs/adr/`, and the Builder can't change files on `main` or `dev`, so neither has the skill.

Requirements on the machine: `vibe` 3.2+, `git`, `jq` (used by the hooks), and `gh` (authenticated) for issues and PRs; `init.sh` warns if any is missing. The backend and database checks also need `oasdiff` plus Redocly CLI, and `squawk`; the scripts fall back to `npx` where possible.

## Use

```bash
vibe --agent planner "Plan issue #123"
# Explore subagents search the code; the plan lands in docs/plans/123-<slug>.md.
# Review it. When you approve:

vibe --agent builder "Implement issue #123"
# Creates feat/123-<slug> from origin/dev, commits the plan first, works
# test-first, runs the checks, and opens a PR into dev. You review and merge.
```

You can also switch agents inside one session with `/agent planner` and `/agent builder`; the guard picks up the switch on the next model call.

## What's inside

```
agents/        planner.toml, builder.toml, explore.toml
prompts/       system prompts (system_prompt_id -> prompts/<id>.md)
skills/        each: SKILL.md + references/ (+ scripts/)
  init/        sets up the project: docs/, .gitignore, AGENTS.md (default agent, /init)
    scripts/   init.sh
  dev-loop/    test-first, debugging, verification (the builder's method)
  git/         branching, commits, PRs, hotfixes, releases
    scripts/   start-branch.sh, open-feature-pr.sh
  backend/     API contracts, errors, auth, observability
    scripts/   check-openapi.sh (spec valid? breaking changes vs dev?)
  database/    migrations, queries, Postgres rules
    scripts/   lint-migrations.sh (Squawk on new migrations)
  frontend/    components, state, accessibility
hooks/         session-agent.sh, pre-tool-guard.sh, lib/guard.sh
hooks.toml     hook registration
config.toml    outside_workdir = "deny", enable_auto_approve = false
```

## Agents

| Agent | Writes | Shell | Notes |
|---|---|---|---|
| Planner | `docs/plans/`, `docs/adr/` only | read-only allowlist; every command asks (`[tools.bash] permission = "ask"`) | never creates branches or writes code |
| Builder | anywhere in the repo except `.vibe/`, `.github/`; nothing while on `main`/`dev` | all, except the denylist below | creates its own branch with `start-branch.sh` |
| Explore | nothing | read-only allowlist (for `rg`/`grep`/`find`; Vibe 3.2 has no grep tool) | subagent; `read_file` and `bash`, no skills; answers with `path:line` |

All agents use the default model.

## Guard

`hooks.toml` registers:
- `session-agent` (`pre_llm`, `session_end`): `pre_tool` payloads carry no agent name, so before every model call this records the session's agent under `${XDG_RUNTIME_DIR:-$TMPDIR}/vibe-guard-<uid>/<session_id>` (mode 700, owner checked). Records older than a day are pruned.
- `pre-tool-guard` (`pre_tool`, `strict = true`): checks `bash`, `process_start`, `write_file` and `edit`/`search_replace` calls. Allow is exit 0 with empty stdout; deny is exit 0 with `{"decision":"deny","reason":"..."}`. A crash, timeout or non-JSON output denies the call.

**Which rules apply.** `planner`, `builder` and `explore` get their own rules. A subagent (own `session_id`, `parent_session_id` set) that is not one of those gets its parent's rules, so anything the planner or builder starts is guarded like them. Agents listed in `GUARD_UNRESTRICTED_AGENTS` in `hooks/lib/guard.sh` (only `default`) are let through. Every other agent, and a session with no record, is denied the guarded tools.

**Read-only allowlist** (planner, Explore, and the builder on `main`/`dev`): one plain command, with no pipes, redirects, `;`, `&&`, `$(...)`, backticks or newlines. The allowed commands are `git status|log|diff|show|fetch`, `git branch` (listing only), `git worktree list`, `ls`, `cat`, `head`, `tail`, `wc`, `rg`, `grep`, `find`, and `gh issue|pr view|list`. Also denied:
- flags that write or run programs (`find -exec/-delete/-fprint*`, `--output`, `rg --pre`)
- `git diff --no-index`
- fetch refspecs with `:`
- `..` paths
- existing paths outside the repository

**Builder denylist.**
- writes to `.vibe/` or `.github/`, in any case and through the shell too (skill scripts excepted)
- on `main`/`dev`, anything but read-only commands, `git switch <branch>` and a plain `start-branch.sh` call (no `;`, `&&`, pipes or `$(...)`, and no other script)
- `git merge`, `gh pr merge`, and `gh api` calls about merging or branch protection
- deleting, moving or resetting `main`/`dev`
- force pushes (`--force*`, `-f`, `+refspec`), pushes to `main`/`dev`, `--all`, `--mirror`

**Limits.** The guard is an early warning, not a security boundary. Shell matching can be bypassed (`sh -c`, git aliases, scripts the builder writes, `process_write` into a process it started). The real controls are `outside_workdir = "deny"`, branch protection, and a token without merge rights. `enable_auto_approve = false` keeps the planner's bash approvals; a user or org config that overrides it removes them.

**Testing.** `hooks/lib/guard.sh` has no Vibe dependency. Feed the hooks JSON by hand:

```bash
echo '{"hook_event_name":"pre_llm","session_id":"t1","agent_name":"planner"}' | .vibe/hooks/session-agent.sh
echo '{"tool_name":"file_system.write_file","tool_input":{"path":"src/app.py"},"cwd":"'"$PWD"'","session_id":"t1"}' \
  | .vibe/hooks/pre-tool-guard.sh
# {"decision":"deny","reason":"the planner can only write under docs/plans/ and docs/adr/"}
```

## Set up GitHub once (by hand)

The real control is branch protection, which an agent must not be able to change. In the repository settings, protect `main` and `dev`: require a pull request with one approval and passing CI, and block force pushes and deletions. Give agents a token without merge or admin rights.

## Design decisions

- **The builder creates the branch**, in its own checkout, with `start-branch.sh`. The planner only writes docs. The guard blocks the builder's file changes on `main`/`dev` until it branches.
- **Parallel work uses Vibe's `--worktree`**, not a separate worktree script: Vibe denies paths outside the working directory (`outside_workdir = "deny"`), which a sibling `../wt/` folder would be. Each Vibe worktree leaves an unused `vibe/<name>` (or named) branch behind.
- **Plans are committed.** `start-branch.sh` commits `docs/plans/<issue>-*.md` as the branch's first commit (`docs(plan): ... (#123)`), so the plan lands in `dev` with the work. Plans for other issues stay untracked.
- **No launcher scripts.** You run `vibe` directly; the guard learns the agent from hooks instead of environment variables.
- **Explore searches through `bash`**: Vibe 3.2's harness has no grep tool (its tools are `bash`, `read_file`, `write_file`, `edit`/`search_replace`, `process_*`, `agents_*`; a `grep` entry in a tool filter matches nothing), so without `bash` a subagent can only read files it is pointed to. The guard limits Explore to the read-only allowlist. The cost is approvals. Under the planner, every Explore search asks, because a subagent's calls must pass the session's rules and the planner sets `[tools.bash] permission = "ask"`. In general, Vibe asks for each exact recursive search (`rg`, `grep -r`).

## Workflow

```mermaid
flowchart LR
  I["Issue with<br/>acceptance criteria"] --> P["Planner<br/>+ Explore"]
  P -->|plan| G1{"human approves plan"}
  G1 --> B["Builder<br/>branch + dev-loop"]
  B -->|PR + evidence| G2{"CI + human merge"}
  G2 --> D[("dev")]
  D -->|release PR| G3{"human merge to main"}
  G3 --> M[("main, tagged")]
```

Docs: https://docs.mistral.ai/vibe/code/cli/agents
