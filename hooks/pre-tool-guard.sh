#!/usr/bin/env bash
# Vibe pre_tool hook. Docs: https://docs.mistral.ai/vibe/code/cli/hooks
#
# stdin:  JSON with tool_name, tool_input, cwd, session_id, ... (no agent name;
#         session-agent.sh records it per session on every pre_agent)
# allow:  exit 0, empty stdout
# deny:   exit 0, stdout {"decision":"deny","reason":"..."}
# Logs go to stderr only; any other stdout is a hook failure (denied under strict).

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/guard.sh
source "$SCRIPT_DIR/lib/guard.sh"

payload=$(cat)

tool_name=$(jq -r '.tool_name // empty' <<<"$payload")
session_id=$(jq -r '.session_id // empty' <<<"$payload")
GUARD_CWD=$(jq -r '.cwd // empty' <<<"$payload")
[[ -n "$GUARD_CWD" ]] || GUARD_CWD=$PWD

# Repository root and current branch of the session's checkout.
GUARD_ROOT=$(git -C "$GUARD_CWD" rev-parse --show-toplevel 2>/dev/null || echo "$GUARD_CWD")
GUARD_BRANCH=$(git -C "$GUARD_ROOT" symbolic-ref --short -q HEAD 2>/dev/null || true)
export GUARD_CWD GUARD_ROOT GUARD_BRANCH

agent=""
if file=$(guard_session_file "$session_id") && [[ -f "$file" ]]; then
    agent=$(<"$file")
fi

# Payloads carry the qualified name (file_system.write_file, process.start);
# the guard works on the names the model sees.
case "$tool_name" in
    process.start) tool=process_start ;;
    file_system.*) tool=${tool_name#file_system.} ;;
    *)             tool=$tool_name ;;
esac

case "$tool" in
    write_file|edit)
        arg=$(jq -r '.tool_input.file_path // .tool_input.path // empty' <<<"$payload") ;;
    bash|process_start)
        arg=$(jq -r '.tool_input.command // empty' <<<"$payload") ;;
    *)
        arg="" ;;
esac

decision=$(guard_decide "$agent" "$tool" "$arg") || true

if [[ "$decision" == "allow" ]]; then
    exit 0
fi

reason=${decision#deny: }
echo "pre-tool-guard: denied $tool_name for agent '${agent:-?}': $reason" >&2
jq -cn --arg reason "$reason" '{decision: "deny", reason: $reason}'
exit 0
