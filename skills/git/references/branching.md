# Branching model

This repository follows **Git Flow** with two protected main branches.

## Branch types

| Branch | Cut from | Merges into | Purpose | Naming | Lifespan |
|--------|----------|-------------|---------|--------|----------|
| `feat/<issue>-<slug>` | `dev` | `dev` | New feature | issue-based | Until merged |
| `fix/<issue>-<slug>` | `dev` | `dev` | Bug fix | issue-based | Until merged |
| `hotfix/<issue>-<slug>` | `main` | `main` (then back to `dev`) | Production fix | issue-based | Until merged |
| `dev` | `main` (once) | `main` | Collection of finished work | permanent | Permanent |
| `main` | — | — | Released versions, tagged | permanent | Permanent |

## Branch naming

- **Format**: `<type>/<issue>-<slug>`
- **Type**: `feat` (feature), `fix` (bug fix), `hotfix` (production fix)
- **Issue**: The GitHub issue number, e.g., `123`
- **Slug**: kebab-case summary, at most 5 words, e.g., `add-refresh-tokens`
- **Example**: `feat/123-add-refresh-tokens`, `fix/456-null-pointer-on-login`, `hotfix/789-db-connection-pool-leak`

## Workflow

### Feature or fix branch

```bash
# Builder, after the plan is approved, from the project root
.vibe/skills/git/scripts/start-branch.sh feat 123 add-refresh-tokens
# On branch feat/123-add-refresh-tokens (from origin/dev)

# Builder commits test-first
git commit -m "test(auth): cover token refresh"
git commit -m "feat(auth): add refresh tokens"

# Builder opens the PR into dev
.vibe/skills/git/scripts/open-feature-pr.sh --title "feat(auth): add refresh tokens (#123)" \
  --summary "..." --evidence "<test output>"

# Human merges with squash; the squash commit
# "feat(auth): add refresh tokens (#123)" drives the version bump
```

### Hotfix branch

```bash
.vibe/skills/git/scripts/start-branch.sh hotfix 789 db-connection-pool-leak
# On branch hotfix/789-db-connection-pool-leak (from origin/main)
git commit -m "fix(db): connection pool leak"
.vibe/skills/git/scripts/open-feature-pr.sh --title "fix(db): connection pool leak (#789)"
# PR targets main. Human merges, then opens main -> dev to back-merge.
```

The builder cannot change files or commit while on `main` or `dev`; the guard hook denies it until `start-branch.sh` has run.

## Protected branches

Both `main` and `dev` are protected:
- ✅ Require pull request with 1 approval
- ✅ Require passing CI check (`ci` job)
- ❌ No force pushes
- ❌ No direct pushes (pull requests only)
- ❌ No bypass for apps or bots
- ❌ No branch deletion

**Only humans merge.** Agents open PRs but never merge.

## Version numbering

Versions are `vX.Y.Z` and are determined by **commit types**:

- `feat`: minor version bump (e.g., v1.0.0 → v1.1.0)
- `fix`: patch version bump (e.g., v1.0.0 → v1.0.1)
- `feat!` or `BREAKING CHANGE:`: major version bump (e.g., v1.0.0 → v2.0.0)

Each PR merged into `dev` delivers one Conventional Commit (via squash merge).
When releasing, aggregate the commits since the last tag and bump accordingly.

See `release.md`.

## Parallel work

The builder works in the checkout its Vibe session runs in, switching branches with `start-branch.sh`. For several issues at once, a human starts each session in its own checkout with Vibe's `--worktree` flag, for example `vibe --worktree wt-123 --agent builder "Implement issue #123"`.

- Vibe creates the worktree from the remote's default branch (`main`), so `.vibe/` must already be on `main` (it gets there through a PR, normally with a release), or the worktree has no agents and no guard.
- `start-branch.sh` then switches the worktree to `feat/123-...` from `origin/dev`. The worktree's own branch (`wt-123`, or `vibe/<name>` without a name) is left unused; delete it with `git branch -D` when you clean up.

## Merge strategies

| Branch → Target | Method | Commit message |
|-----------------|--------|-----------------|
| `feat/*` → `dev` | Squash | Conventional Commit + `(#<issue>)` |
| `fix/*` → `dev` | Squash | Conventional Commit + `(#<issue>)` |
| `hotfix/*` → `main` | Merge (no ff) | `v<version> - <headline>` |
| `dev` → `main` | Merge (no ff) | `v<version> - <headline>` |
| `main` → `dev` | Merge (no ff) | Back-merge after hotfix or release |

## Related

- Commits: `commits.md`
- Pull requests: `feature-pr.md`
- Hotfix flow: `hotfix.md`
- Release: `release.md`
