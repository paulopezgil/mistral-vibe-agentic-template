# Release process

The release process moves finished work from `dev` into a tagged version on `main`.

## Current status

**Manual release** is documented in `docs/guides/manual-release.md`.

**Release automation** is pending (see `docs/future/p3-release-automation.md`). The goal is to replace manual steps with CI.

## For now: manual steps

See `docs/guides/manual-release.md` for:
1. Determining the new version (X.Y.Z based on commit types since the last tag).
2. Opening a PR `dev` → `main` titled `vX.Y.Z - Headline`.
3. Merging with a merge commit (creates one clean release commit).
4. Tagging the commit with `vX.Y.Z`.
5. Back-merging `main` → `dev`.

## Future: automated release

The plan (P3) is to automate:
- Version calculation (from commit types using **git-cliff**).
- Changelog generation.
- Tag creation.
- Back-merge PR opening.

The human decides *when* to release and writes the headline. CI handles the rest.

## References

- Versioning: `docs/guides/manual-release.md`
- Conventional Commits: `commits.md`
- Future: `docs/future/p3-release-automation.md`
- ADR: `docs/adr/0011-git-flow-branching.md`, `docs/adr/0012-conventional-commits.md`
