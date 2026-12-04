#!/usr/bin/env bash
# Role-based guard logic, independent of Vibe I/O.
# Sourced by hooks/pre-tool-guard.sh and hooks/session-agent.sh.
#
#   guard_resolve_role <own_agent> <parent_agent>   -> prints a role
#   guard_decide <role> <tool> <arg>                -> prints "allow" or "deny: <reason>"
#
# Env (set by pre-tool-guard.sh from the payload):
#   GUARD_CWD     session cwd, for relative paths
#   GUARD_ROOT    git toplevel of GUARD_CWD (the boundary)
#   GUARD_BRANCH  current branch of GUARD_ROOT ("" if detached)
#
# Shell matching is best effort and can be bypassed (sh -c, git aliases,
# scripts). Branch protection on main/dev is the real control.

# Agents with rules in this file.
GUARD_RESTRICTED_AGENTS=(planner builder explore)
# Agents the guard lets through unchanged. Edit this list to allow your own
# agents; any agent not listed here or above is denied the guarded tools.
GUARD_UNRESTRICTED_AGENTS=(default)

S='[[:space:]]'
# "git", optionally with -C <dir> / -c <k=v> options, then whitespace
GIT="(^|[^[:alnum:]_.-])git(${S}+-[Cc]${S}*[^[:space:]]+)*${S}+"
PROTECTED_BRANCH_RE='^(main|dev)$'
START_BRANCH='.vibe/skills/git/scripts/start-branch.sh <feat|fix|hotfix> <issue> <slug>'

_allow() { echo "allow"; return 0; }
_deny()  { echo "deny: $1"; return 1; }
_in()    { local x="$1" a; shift; for a in "$@"; do [[ "$a" == "$x" ]] && return 0; done; return 1; }
_lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }

# ---------------------------------------------------------------- session state

# Per-session agent record, private to this user.
guard_state_dir() {
    local dir="${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}/vibe-guard-$(id -u)"
    mkdir -p -m 700 "$dir" 2>/dev/null || return 1
    [[ -d "$dir" && ! -L "$dir" && -O "$dir" ]] || return 1
    echo "$dir"
}

guard_session_file() {
    local sid="$1" dir
    [[ "$sid" =~ ^[A-Za-z0-9._-]+$ ]] || return 1
    dir=$(guard_state_dir) || return 1
    echo "$dir/$sid"
}

guard_read_agent() {
    local file
    if file=$(guard_session_file "$1") && [[ -f "$file" ]]; then
        cat "$file"
    fi
}

# ---------------------------------------------------------------- roles

# A restricted agent keeps its own rules. Anything else running under a
# restricted parent (a subagent) inherits the parent's rules. Otherwise only
# agents named in GUARD_UNRESTRICTED_AGENTS are let through.
guard_resolve_role() {
    local own="$1" parent="$2"
    if _in "$own" "${GUARD_RESTRICTED_AGENTS[@]}"; then echo "$own"; return; fi
    if _in "$parent" "${GUARD_RESTRICTED_AGENTS[@]}"; then echo "$parent"; return; fi
    if [[ -n "$own" ]]; then
        if _in "$own" "${GUARD_UNRESTRICTED_AGENTS[@]}"; then echo unrestricted; else echo "unknown:$own"; fi
        return
    fi
    if [[ -n "$parent" ]] && _in "$parent" "${GUARD_UNRESTRICTED_AGENTS[@]}"; then echo unrestricted; return; fi
    echo "unknown:"
}

guard_decide() {
    local role="$1" tool="$2" arg="$3"

    case "$tool" in
        write_file|edit|bash|process_start) ;;
        *) _allow; return 0 ;;
    esac

    case "$role" in
        planner|builder|explore) ;;
        unrestricted) _allow; return 0 ;;
        unknown:)
            _deny "no agent recorded for this session (the pre_llm hook did not run); check .vibe/hooks.toml"; return 1 ;;
        *)
            _deny "agent '${role#unknown:}' is not known to the guard; add it to GUARD_UNRESTRICTED_AGENTS in .vibe/hooks/lib/guard.sh"; return 1 ;;
    esac

    # Background processes accept input later (process_write), which the guard
    # can't check; read-only roles only get one-shot bash.
    if [[ "$tool" == process_start && "$role" != builder ]]; then
        _deny "the $role cannot start background processes; use bash"; return 1
    fi

    case "$tool" in
        write_file|edit)    "_guard_${role}_write" "$arg" ;;
        bash|process_start) "_guard_${role}_shell" "$arg" ;;
    esac
}

# ---------------------------------------------------------------- paths

_root() { local r="${GUARD_ROOT:-${GUARD_CWD:-$PWD}}"; echo "${r%/}"; }

# Absolute form of a path, without resolving symlinks or requiring it to exist.
_abs_path() {
    local path="$1"
    [[ "$path" == /* ]] || path="${GUARD_CWD:-$PWD}/$path"
    echo "$path"
}

_has_dotdot() { [[ "$1" =~ (^|/)\.\.(/|$) ]]; }

# .vibe/ or .github/ as a path component, any case (macOS file systems are
# case-insensitive, so .VIBE/ is the same folder).
_touches_config() { [[ "$(_lower "$1")" =~ (^|[^[:alnum:]_-])\.(vibe|github)(/|[[:space:]\"\']|$) ]]; }

# ---------------------------------------------------------------- writes

_guard_explore_write() { _deny "Explore is read-only"; }

_guard_planner_write() {
    local path="$1" abs root
    [[ -n "$path" ]] || { _deny "no file path in tool input"; return 1; }
    _has_dotdot "$path" && { _deny "write paths must not contain '..'"; return 1; }
    abs=$(_abs_path "$path"); root=$(_root)
    if [[ "$abs" == "$root/docs/plans/"* || "$abs" == "$root/docs/adr/"* ]]; then
        _allow; return 0
    fi
    _deny "the planner can only write under docs/plans/ and docs/adr/"
}

_guard_builder_write() {
    local path="$1" abs root rel
    [[ -n "$path" ]] || { _deny "no file path in tool input"; return 1; }
    _has_dotdot "$path" && { _deny "write paths must not contain '..'"; return 1; }
    abs=$(_abs_path "$path"); root=$(_root)
    if [[ "$abs" != "$root/"* ]]; then
        _deny "the builder can only write inside the repository ($root)"; return 1
    fi
    rel="${abs#"$root"/}"
    if _touches_config "$rel"; then
        _deny "the builder cannot write to .vibe/ or .github/; ask a human"; return 1
    fi
    if [[ "${GUARD_BRANCH:-}" =~ $PROTECTED_BRANCH_RE ]]; then
        _deny "the builder cannot change files on $GUARD_BRANCH; first run $START_BRANCH"; return 1
    fi
    _allow
}

# ---------------------------------------------------------------- shell

_has_shell_syntax() { [[ "$1" == *[\|\&\;\<\>\`$'\n']* || "$1" == *'$('* ]]; }

# One plain, read-only command. Used by the planner, Explore, and the builder
# while it is on main or dev.
_guard_readonly_shell() {
    local cmd="$1" who="$2"

    if _has_shell_syntax "$cmd"; then
        _deny "$who commands cannot use pipes, redirects, chaining, or substitution; run one command at a time"
        return 1
    fi

    # Flags that make otherwise read-only commands write, run programs, or read
    # outside the repository.
    local W='(^|[[:space:]])'
    if [[ "$cmd" =~ ${W}(-delete|-exec|-execdir|-ok|-okdir|-fprint|-fprint0|-fprintf|-fls)([[:space:]]|$) ]] \
        || [[ "$cmd" =~ ${W}--(output|pre|no-index)(=|[[:space:]]|$) ]]; then
        _deny "$who commands cannot use flags that write files, run programs, or read outside the repository"
        return 1
    fi

    # git fetch with a refspec (origin dev:dev) moves local branches.
    if [[ "$cmd" =~ ^git${S}+fetch && "$cmd" == *:* ]]; then
        _deny "$who cannot fetch into local branches (no refspecs with ':')"; return 1
    fi

    # Existing paths outside the repository. Non-existent ones (search patterns
    # like /api/users) are fine.
    local tok val root
    local -a toks
    root=$(_root)
    read -ra toks <<<"$cmd"
    for tok in "${toks[@]}"; do
        val="${tok#*=}"; [[ "$tok" == -*=* ]] || val="$tok"
        val="${val#[\"\']}"; val="${val%[\"\']}"
        if _has_dotdot "$val"; then
            _deny "$who commands must not use '..' paths"; return 1
        fi
        [[ "$val" == "~"* ]] && val="$HOME${val#\~}"
        if [[ "$val" == /* && "$val" != "$root" && "$val" != "$root/"* && -e "$val" ]]; then
            _deny "$who commands cannot read outside the repository ($val)"; return 1
        fi
    done

    local allowed=(
        "^git${S}+(status|log|diff|show|fetch)(${S}|$)"
        "^git${S}+worktree${S}+list(${S}|$)"
        "^git${S}+branch(${S}+(-a|-r|-v|-vv|--all|--remotes|--list|--show-current|--verbose))*${S}*$"
        "^(ls|cat|head|tail|wc|rg|grep|find)(${S}|$)"
        "^gh${S}+(issue|pr)${S}+(view|list)(${S}|$)"
    )
    local pattern
    for pattern in "${allowed[@]}"; do
        if [[ "$cmd" =~ $pattern ]]; then _allow; return 0; fi
    done
    _deny "$who command not in the read-only allowlist (git status/log/diff/show/fetch/branch, git worktree list, ls, cat, head, tail, wc, rg, grep, find, gh issue|pr view|list)"
}

_guard_planner_shell() { _guard_readonly_shell "$1" "planner"; }
_guard_explore_shell() { _guard_readonly_shell "$1" "Explore"; }

# A call to one of the skills' scripts: .vibe/skills/<skill>/scripts/<name>.sh
_SKILL_SCRIPT_RE="^((bash|sh)${S}+)?(\./)?\.vibe/skills/[a-z0-9_-]+/scripts/[a-z0-9_-]+\.sh(${S}|$)"

_guard_builder_shell() {
    local cmd="$1" lcmd
    lcmd=$(_lower "$cmd")

    # Skill scripts, as long as nothing else in the command touches .vibe/ or .github/.
    # This only exempts the command from the .vibe/ check below; the merge and
    # push checks still run on the whole command. (Shell syntax stays allowed
    # here: open-feature-pr.sh takes --evidence "$(npm test 2>&1 | tail)".)
    local is_script=0
    if [[ "$cmd" =~ $_SKILL_SCRIPT_RE ]]; then
        local rest="${cmd#"${BASH_REMATCH[0]}"}"
        _touches_config "$rest" || is_script=1
    fi

    # On main or dev: only read-only commands, switching branches, and a plain
    # start-branch.sh call (no other script, and no shell syntax, so nothing
    # can ride along after it).
    if [[ "${GUARD_BRANCH:-}" =~ $PROTECTED_BRANCH_RE ]]; then
        if ! _has_shell_syntax "$cmd" && [[ "$cmd" =~ ^((bash|sh)${S}+)?(\./)?\.vibe/skills/git/scripts/start-branch\.sh(${S}|$) ]]; then
            _allow; return 0
        fi
        if [[ "$cmd" =~ ^git${S}+(switch|checkout)${S}+[A-Za-z0-9._/-]+${S}*$ ]]; then
            _allow; return 0
        fi
        if _guard_readonly_shell "$cmd" "builder" >/dev/null; then
            _allow; return 0
        fi
        _deny "on $GUARD_BRANCH the builder can only run read-only commands; first run $START_BRANCH"
        return 1
    fi

    # .vibe/ and .github/ through the shell (cp, sed -i, mv, ...).
    if (( ! is_script )) && _touches_config "$cmd" \
        && ! _guard_readonly_shell "$cmd" "builder" >/dev/null; then
        _deny "the builder cannot change .vibe/ or .github/; ask a human"; return 1
    fi

    if [[ "$cmd" =~ ${GIT}merge(${S}|$) ]]; then
        _deny "the builder cannot run git merge"; return 1
    fi
    if [[ "$cmd" =~ (^|[^[:alnum:]_.-])gh${S}+pr${S}+merge(${S}|$) ]]; then
        _deny "the builder cannot merge PRs (gh pr merge); a human merges"; return 1
    fi
    if [[ "$lcmd" =~ (^|[^[:alnum:]_.-])gh${S}+api(${S}|$) && "$lcmd" =~ merge|protection|/rulesets ]]; then
        _deny "the builder cannot merge or change branch protection through gh api"; return 1
    fi

    # Deleting, moving or resetting main/dev locally.
    local branch_op="${GIT}(branch|update-ref|checkout|switch)${S}"
    if [[ "$cmd" =~ $branch_op ]]; then
        local -a toks
        local seg tok op flagged=0 target=0
        op="${BASH_REMATCH[3]}"   # groups 1-2 belong to $GIT
        seg="${cmd#*"${BASH_REMATCH[0]}"}"; seg="${seg%%[;&|]*}"
        read -ra toks <<<"$seg"
        [[ "$op" == update-ref ]] && flagged=1
        for tok in "${toks[@]}"; do
            case "$tok" in
                --delete|--move|--copy|--force|--force-create|-B|-C) flagged=1 ;;
                --*) ;;
                -*[dDmMcCf]*) [[ "$op" == branch ]] && flagged=1 ;;
            esac
            [[ "$tok" =~ ^(refs/heads/)?(main|dev)$ ]] && target=1
        done
        if (( flagged && target )); then
            _deny "the builder cannot delete, move or reset main or dev"; return 1
        fi
    fi

    # Every "git push" segment up to the next ; & | or newline.
    local rest="$cmd" tok
    local -a toks
    while [[ "$rest" =~ ${GIT}push(${S}[^\;\&\|$'\n']*)?(.*)$ ]]; do
        read -ra toks <<<"${BASH_REMATCH[3]}"
        rest="${BASH_REMATCH[4]}"
        for tok in "${toks[@]}"; do
            case "$tok" in
                --force|--force=*|--force-with-lease|--force-with-lease=*|--force-if-includes)
                    _deny "the builder cannot force-push"; return 1 ;;
                --all|--mirror)
                    _deny "the builder cannot push all branches"; return 1 ;;
                --*) ;;
                -*f*)
                    _deny "the builder cannot force-push"; return 1 ;;
                +*)
                    _deny "the builder cannot force-push (+refspec)"; return 1 ;;
            esac
            if [[ "$tok" != -* && "$tok" =~ (^|:|refs/heads/)(main|dev)$ ]]; then
                _deny "the builder cannot push to main or dev"; return 1
            fi
        done
    done

    _allow
}
