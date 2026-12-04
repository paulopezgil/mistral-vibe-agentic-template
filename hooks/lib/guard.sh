#!/usr/bin/env bash
# Role-based guard logic, independent of Vibe I/O.
# Sourced by hooks/pre-tool-guard.sh and hooks/session-agent.sh.
#
# guard_decide <agent> <tool> <arg>
#   agent: the session's agent name, recorded by session-agent.sh ("" if unknown)
#   tool:  model-facing tool name (write_file, edit, bash, process_start, ...)
#   arg:   file path for write_file/edit, command for bash/process_start
# Prints "allow" (returns 0) or "deny: <reason>" (returns 1).
#
# Env (set by pre-tool-guard.sh from the payload):
#   GUARD_CWD     session cwd, for relative paths
#   GUARD_ROOT    git toplevel of GUARD_CWD (the planner/builder boundary)
#   GUARD_BRANCH  current branch of GUARD_ROOT ("" if detached)
#
# Shell matching is best effort and can be bypassed (sh -c, git aliases,
# scripts). Branch protection on main/dev is the real control.

S='[[:space:]]'
# "git", optionally with -C <dir> / -c <k=v> options, then whitespace
GIT="(^|[^[:alnum:]_.-])git(${S}+-[Cc]${S}*[^[:space:]]+)*${S}+"
PROTECTED_BRANCH_RE='^(main|dev)$'

_allow() { echo "allow"; return 0; }
_deny()  { echo "deny: $1"; return 1; }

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

guard_decide() {
    local agent="$1" tool="$2" arg="$3" role

    case "$tool" in
        write_file|edit|bash|process_start) ;;
        *) _allow; return 0 ;;
    esac

    case "$agent" in
        planner|builder) role=$agent ;;
        "") _deny "unknown agent for this session (the pre_agent hook did not record it); check .vibe/hooks.toml"; return 1 ;;
        *)  _allow; return 0 ;;  # not one of ours (default, lean, custom): no extra rules
    esac

    case "$tool" in
        write_file|edit)    "_guard_${role}_write" "$arg" ;;
        bash|process_start) "_guard_${role}_shell" "$arg" ;;
    esac
}

# Absolute form of a path, without resolving symlinks or requiring it to exist.
_abs_path() {
    local path="$1"
    [[ "$path" == /* ]] || path="${GUARD_CWD:-$PWD}/$path"
    echo "$path"
}

_has_dotdot() { [[ "$1" =~ (^|/)\.\.(/|$) ]]; }

_guard_planner_write() {
    local path="$1"
    [[ -n "$path" ]] || { _deny "no file path in tool input"; return 1; }
    _has_dotdot "$path" && { _deny "write paths must not contain '..'"; return 1; }

    local abs root
    abs=$(_abs_path "$path")
    root="${GUARD_ROOT:-${GUARD_CWD:-$PWD}}"
    if [[ "$abs" == "$root/docs/plans/"* || "$abs" == "$root/docs/adr/"* ]]; then
        _allow; return 0
    fi
    _deny "the planner can only write under docs/plans/ and docs/adr/"
}

_guard_builder_write() {
    local path="$1" root="${GUARD_ROOT:-${GUARD_CWD:-$PWD}}"
    root="${root%/}"
    [[ -n "$path" ]] || { _deny "no file path in tool input"; return 1; }
    _has_dotdot "$path" && { _deny "write paths must not contain '..'"; return 1; }

    local abs
    abs=$(_abs_path "$path")
    if [[ "$abs" != "$root/"* ]]; then
        _deny "the builder can only write inside the repository ($root)"; return 1
    fi
    local rel="${abs#"$root"/}"
    if [[ "$rel" == .vibe/* || "$rel" == .github/* || "$rel" == */.vibe/* || "$rel" == */.github/* ]]; then
        _deny "the builder cannot write to .vibe/ or .github/; ask a human"; return 1
    fi
    if [[ "${GUARD_BRANCH:-}" =~ $PROTECTED_BRANCH_RE ]]; then
        _deny "the builder cannot change files on $GUARD_BRANCH; first run .vibe/skills/git/scripts/start-branch.sh <feat|fix|hotfix> <issue> <slug>"; return 1
    fi
    _allow
}

_guard_planner_shell() {
    local cmd="$1"

    # One plain command only: no pipes, redirects, chaining, substitution, or newlines.
    if [[ "$cmd" == *[\|\&\;\<\>\`$'\n']* || "$cmd" == *'$('* ]]; then
        _deny "planner commands cannot use pipes, redirects, chaining, or substitution; run one command at a time"
        return 1
    fi

    # Flags that make otherwise read-only commands write or execute.
    local W='(^|[[:space:]])'
    if [[ "$cmd" =~ ${W}(-delete|-exec|-execdir|-ok|-okdir|-fprint|-fprint0|-fprintf|-fls)([[:space:]]|$) ]] \
        || [[ "$cmd" =~ ${W}--output(=|[[:space:]]|$) ]] \
        || [[ "$cmd" =~ ${W}--pre(=|[[:space:]]|$) ]]; then
        _deny "planner commands cannot use flags that write files or run programs"
        return 1
    fi

    local allowed=(
        "^git${S}+(status|log|diff|show|fetch)(${S}|$)"
        "^git${S}+worktree${S}+list(${S}|$)"
        "^git${S}+branch(${S}+(-a|-r|-v|-vv|--all|--remotes|--list|--show-current|--verbose))*${S}*$"
        "^(ls|cat|rg|grep|find)(${S}|$)"
        "^gh${S}+(issue|pr)${S}+(view|list)(${S}|$)"
    )
    local pattern
    for pattern in "${allowed[@]}"; do
        if [[ "$cmd" =~ $pattern ]]; then _allow; return 0; fi
    done
    _deny "planner command not in the read-only allowlist (git status/log/diff/show/fetch/branch, git worktree list, ls, cat, rg, grep, find, gh issue|pr view|list)"
}

_guard_builder_shell() {
    local cmd="$1"

    if [[ "$cmd" =~ ${GIT}merge(${S}|$) ]]; then
        _deny "the builder cannot run git merge"; return 1
    fi
    if [[ "${GUARD_BRANCH:-}" =~ $PROTECTED_BRANCH_RE && "$cmd" =~ ${GIT}commit(${S}|$) ]]; then
        _deny "the builder cannot commit on $GUARD_BRANCH; first run .vibe/skills/git/scripts/start-branch.sh <feat|fix|hotfix> <issue> <slug>"; return 1
    fi
    if [[ "$cmd" =~ (^|[^[:alnum:]_.-])gh${S}+pr${S}+merge(${S}|$) ]]; then
        _deny "the builder cannot merge PRs (gh pr merge); a human merges"; return 1
    fi

    # Inspect every "git push" segment up to the next ; & | or newline.
    local rest="$cmd" tok
    local -a toks
    while [[ "$rest" =~ ${GIT}push(${S}[^\;\&\|$'\n']*)?(.*)$ ]]; do
        read -ra toks <<<"${BASH_REMATCH[3]}"
        rest="${BASH_REMATCH[4]}"
        for tok in "${toks[@]}"; do
            case "$tok" in
                --force|--force=*|--force-with-lease|--force-with-lease=*|--force-if-includes)
                    _deny "the builder cannot force-push"; return 1 ;;
                --*) ;;
                -*f*)
                    _deny "the builder cannot force-push"; return 1 ;;
                +*)
                    _deny "the builder cannot force-push (+refspec)"; return 1 ;;
            esac
            if [[ "$tok" == --all || "$tok" == --mirror ]]; then
                _deny "the builder cannot push all branches"; return 1
            fi
            if [[ "$tok" != -* && "$tok" =~ (^|:|refs/heads/)(main|dev)$ ]]; then
                _deny "the builder cannot push to main or dev"; return 1
            fi
        done
    done

    _allow
}
