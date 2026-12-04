#!/usr/bin/env bash
# Regression tests for the guard. No Vibe needed.
# Run from anywhere: bash .vibe/hooks/tests/guard_test.sh

set -uo pipefail

HOOKS="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=../lib/guard.sh
source "$HOOKS/lib/guard.sh"

pass=0 fail=0
check() {  # check <allow|deny> <role> <tool> <arg>
    local want="$1" got
    got=$(guard_decide "$2" "$3" "$4") || true
    got=${got%%:*}
    if [[ "$got" == "$want" ]]; then
        pass=$((pass + 1))
    else
        fail=$((fail + 1))
        printf 'FAIL  want %-5s got %-5s  %-8s %-10s %s\n' "$want" "$got" "$2" "$3" "$4"
    fi
}
role() {  # role <expected> <own> <parent>
    local got
    got=$(guard_resolve_role "$2" "$3")
    if [[ "$got" == "$1" ]]; then pass=$((pass + 1)); else
        fail=$((fail + 1)); echo "FAIL  role('$2','$3') = '$got', want '$1'"; fi
}

# ---- roles
role explore      explore  ""
role planner      ""       planner
role builder      reviewer builder
role explore      explore  builder
role builder      default  builder
role unrestricted default  ""
role unrestricted ""       default
role "unknown:"   ""       ""
role "unknown:reviewer" reviewer ""
role "unknown:reviewer" reviewer default

export GUARD_ROOT=/nonexistent/repo GUARD_CWD=/nonexistent/repo

# ---- any role: unguarded tools pass
check allow "unknown:" read_file "x"
check deny  "unknown:" bash "ls"
check deny  "unknown:reviewer" write_file "src/a.ts"
check allow unrestricted bash "rm -rf src"

# ---- planner
export GUARD_BRANCH=dev
check allow planner write_file "docs/plans/1-x.md"
check allow planner edit "/nonexistent/repo/docs/adr/0001-x.md"
check deny  planner write_file "src/a.py"
check deny  planner write_file "docs/plans/../../x"
check allow planner bash "git status"
check allow planner bash "rg -n refresh src"
check allow planner bash "rg /api/users src"
check allow planner bash "git fetch origin"
check allow planner bash "gh issue view 123"
check deny  planner bash "cat /etc/passwd"
check deny  planner bash "ls ~"
check deny  planner bash "git diff --no-index /etc/passwd x"
check deny  planner bash "git fetch origin dev:dev"
check deny  planner bash "cat ../secret"
check deny  planner bash "ls | cat"
check deny  planner bash "git status && rm x"
check deny  planner bash "git checkout -b x"
check deny  planner bash "git branch newbranch"
check deny  planner bash "find . -fprintf out %p"
check deny  planner bash "rg --pre sh x"
check deny  planner process_start "git status"

# ---- explore
check deny  explore write_file "docs/plans/1-x.md"
check deny  explore bash "rm -rf src"
check allow explore bash "rg -n token src"
check allow explore bash "find src -name *.ts"

# ---- builder on a feature branch
export GUARD_BRANCH=feat/1-x
check allow builder write_file "src/a.py"
check deny  builder write_file "/etc/x"
check deny  builder write_file ".vibe/hooks.toml"
check deny  builder write_file ".VIBE/hooks.toml"
check deny  builder edit "pkg/.github/workflows/ci.yml"
check allow builder bash "npm test"
check allow builder bash "cat .github/workflows/ci.yml"
check deny  builder bash "cp x .vibe/hooks/lib/guard.sh"
check deny  builder bash "sed -i s/a/b/ .github/workflows/ci.yml"
check deny  builder bash "echo x > .Vibe/config.toml"
check allow builder bash '.vibe/skills/git/scripts/open-feature-pr.sh --title "feat(a): b (#1)" --evidence "$(npm test 2>&1 | tail -5)"'
check allow builder bash ".vibe/skills/backend/scripts/check-openapi.sh openapi.yaml"
check deny  builder bash ".vibe/skills/git/scripts/start-branch.sh feat 1 x; cp a .vibe/b"
check deny  builder bash "git merge dev"
check deny  builder bash "gh pr merge 5 --squash"
check deny  builder bash "gh api -X PUT repos/o/r/pulls/5/merge"
check deny  builder bash "gh api -X DELETE repos/o/r/branches/dev/protection"
check allow builder bash "gh api repos/o/r/issues/5"
check deny  builder bash "git branch -D dev"
check deny  builder bash "git branch -m dev old"
check deny  builder bash "git update-ref refs/heads/dev HEAD"
check deny  builder bash "git checkout -B dev"
check deny  builder bash "git switch -C main"
check allow builder bash "git branch -d feat/0-old"
check allow builder bash "git checkout -b feat/2-y"
check allow builder bash "git push -u origin feat/1-x"
check deny  builder bash "git push --force"
check deny  builder bash "git push -uf origin feat/1-x"
check deny  builder bash "git push --force-with-lease=feat/1-x"
check deny  builder bash "git push origin +feat/1-x"
check deny  builder bash "git push origin HEAD:dev"
check deny  builder bash "git push origin :dev"
check deny  builder bash "git push origin refs/heads/main"
check deny  builder bash "git push --all"
check deny  builder bash "git status; git push origin main"
check allow builder bash "git commit -m 'feat(a): b'"

# ---- builder on dev
export GUARD_BRANCH=dev
check deny  builder write_file "src/a.py"
check deny  builder bash "sed -i s/a/b/ src/a.py"
check deny  builder bash "git commit -m x"
check deny  builder bash "npm install"
check allow builder bash "git status"
check allow builder bash ".vibe/skills/git/scripts/start-branch.sh feat 1 add-x"
check allow builder bash "bash .vibe/skills/git/scripts/start-branch.sh hotfix 2 y"
check deny  builder bash ".vibe/skills/git/scripts/start-branch.sh feat 1 x; git push origin dev"
check deny  builder bash ".vibe/skills/git/scripts/start-branch.sh feat 1 x && rm -rf src"
check deny  builder bash ".vibe/skills/git/scripts/start-branch.sh feat 1 x | tee log"
check deny  builder bash ".vibe/skills/git/scripts/start-branch.sh \$(echo feat) 1 x"
check deny  builder bash ".vibe/skills/init/scripts/init.sh"
check deny  builder bash ".vibe/skills/git/scripts/open-feature-pr.sh --title 'feat(a): b (#1)'"
check deny  builder bash ".vibe/skills/database/scripts/lint-migrations.sh"
check allow builder bash "git switch feat/1-x"
check deny  builder bash "git switch -c feat/1-x"

# ---- the hook scripts end to end
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export XDG_RUNTIME_DIR="$tmp/run"
mkdir -p "$XDG_RUNTIME_DIR" "$tmp/repo"
git -C "$tmp/repo" init -q -b feat/1-x
hook() { "$HOOKS/$1"; }
e2e() {  # e2e <allow|deny> <json>
    local out want="$1"
    out=$(printf '%s' "$2" | hook pre-tool-guard.sh 2>/dev/null)
    if { [[ "$want" == allow && -z "$out" ]] || [[ "$want" == deny && "$out" == '{"decision":"deny"'* ]]; }; then
        pass=$((pass + 1))
    else
        fail=$((fail + 1)); echo "FAIL  e2e want $want: $2 -> $out"
    fi
}
cwd="\"cwd\":\"$tmp/repo\""
echo '{"hook_event_name":"pre_llm","session_id":"P1","agent_name":"planner"}' | hook session-agent.sh
echo '{"hook_event_name":"pre_llm","session_id":"S1","parent_session_id":"P1","agent_name":"reviewer"}' | hook session-agent.sh
echo '{"hook_event_name":"pre_llm","session_id":"B1","agent_name":"builder"}' | hook session-agent.sh
e2e allow "{\"tool_name\":\"file_system.write_file\",\"tool_input\":{\"path\":\"docs/plans/1-x.md\"},$cwd,\"session_id\":\"P1\"}"
e2e deny  "{\"tool_name\":\"file_system.write_file\",\"tool_input\":{\"path\":\"src/a.ts\"},$cwd,\"session_id\":\"P1\"}"
# subagent of the planner, own name unknown: planner rules
e2e deny  "{\"tool_name\":\"file_system.write_file\",\"tool_input\":{\"path\":\"src/a.ts\"},$cwd,\"session_id\":\"S1\",\"parent_session_id\":\"P1\"}"
e2e deny  "{\"tool_name\":\"file_system.bash\",\"tool_input\":{\"command\":\"rm -rf src\"},$cwd,\"session_id\":\"S1\",\"parent_session_id\":\"P1\"}"
# subagent with no record of its own: parent's rules
e2e deny  "{\"tool_name\":\"file_system.bash\",\"tool_input\":{\"command\":\"rm -rf src\"},$cwd,\"session_id\":\"S2\",\"parent_session_id\":\"P1\"}"
e2e allow "{\"tool_name\":\"file_system.search_replace\",\"tool_input\":{\"file_path\":\"src/a.ts\"},$cwd,\"session_id\":\"B1\"}"
e2e deny  "{\"tool_name\":\"file_system.edit\",\"tool_input\":{\"file_path\":\".vibe/x\"},$cwd,\"session_id\":\"B1\"}"
e2e deny  "{\"tool_name\":\"process.start\",\"tool_input\":{\"command\":\"git push --force\"},$cwd,\"session_id\":\"B1\"}"
e2e deny  "{\"tool_name\":\"file_system.bash\",\"tool_input\":{\"command\":\"ls\"},$cwd,\"session_id\":\"NOPE\"}"
e2e deny  "{\"tool_name\":\"file_system.bash\",\"tool_input\":{\"command\":\"ls\"},$cwd,\"session_id\":\"../x\"}"
echo '{"hook_event_name":"session_end","session_id":"P1"}' | hook session-agent.sh
if [[ -f "$XDG_RUNTIME_DIR/vibe-guard-$(id -u)/P1" ]]; then
    fail=$((fail + 1)); echo "FAIL  session_end did not remove P1"
else
    pass=$((pass + 1))
fi

echo "$pass passed, $fail failed"
[[ $fail -eq 0 ]]
