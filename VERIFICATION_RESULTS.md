# MISTRAL VIBE 3.2.x VERIFICATION RESULTS

**Status:** Critical fixes needed before use

## ✅ Verified & Correct
- 3-agent structure (agent, agent, subagent)
- Skill structure (.md files with YAML frontmatter)
- Branching model and workflow
- Guard logic concept (hook-based access control)

## ❌ MUST FIX - Breaking Changes

### 1. HOOKS CONFIGURATION
**Current (WRONG):**
```toml
# config.toml
[hooks]
pre_tool = { script = ".vibe/hooks/pre-tool-guard.sh" }
```

**Correct:**
```toml
# .vibe/hooks.toml (NEW FILE)
[[hooks]]
name = "pre-tool-guard"
type = "pre_tool"
match = "re:bash|process_start|write_file|edit"
command = "./scripts/pre-tool-guard.sh"
strict = true
```

### 2. HOOK RESPONSE FORMAT
**Current (WRONG):**
```bash
# Returns "allow" or "deny: reason"
echo "allow"
```

**Correct:**
```bash
# Allow: exit 0, nothing on stdout
# Deny: JSON response
echo '{"decision":"deny","reason":"..."}'
exit 1
```

### 3. TOOL NAMES
**Current (WRONG):**
- `read` → should be `read_file`
- `write` → should be `write_file`
- `search_replace` → should be `edit`

**Update everywhere:**
- agents/*.toml
- scripts/
- docs/
- guard.sh logic

### 4. MODEL KEY
**Current (WRONG):**
```toml
# model = "..."
```

**Correct:**
```toml
active_model = "claude-opus-5-5"
```

### 5. SUBAGENT MARKER
**Current (WRONG):**
```toml
# is_main_agent = true
```

**Correct:**
```toml
agent_type = "subagent"
description = "Read-only search agent"
```

### 6. SKILLS & PROMPTS LOCATION
**Current:** Looking in `templates/.vibe/` paths
**Correct:** 
- Prompts: `.vibe/prompts/` (exists, correct)
- Skills: Either `.vibe/skills/` or add `skill_paths = ["skills"]` in config.toml

### 7. ENVIRONMENT VARIABLES
**Current (WRONG):**
```bash
export VIBE_AGENT_ROLE="planner"  # Conflicts with Vibe's config overrides
export VIBE_WORKTREE_ROOT="/tmp/wt/123"
```

**Correct:**
```bash
export MYPROJ_AGENT_ROLE="planner"
export MYPROJ_WORKTREE_ROOT="/tmp/wt/123"
```

### 8. APPROVAL POLICIES
**Current (INCOMPLETE):**
```bash
vibe --agent builder --approval-policy accept-edits
```

**Correct (4 options exist):**
- `ask` - ask on each decision
- `accept-edits` (default) - accept edits, ask on tool calls
- `smart-approve` - auto-approve low-risk decisions
- `auto-approve` - auto-approve everything

## ⚠️ DESIGN DECISIONS TO MAKE

**Inline prompts vs. separate files:**
- Current: separate `prompts/` files
- Alternative: use `instructions` key in agent config (adds to Vibe's built-in prompt)

**Recommendation:** Keep separate files (cleaner, easier to edit)

**MCP servers per-agent:**
- Vibe doesn't support per-agent MCP config
- Workaround: use `disabled_tools = ["server_*"]` to hide tools

**Recommendation:** Configure globally, hide tools per-agent as needed

## 📋 TODO(VERIFY-VIBE) Items Still Pending

Lower priority (design/optimization):
- [ ] Nested skill structure (more than 1 level deep)
- [ ] Skill versioning strategy
- [ ] Reference files in skills (not documented by Vibe)
- [ ] Whether `instructions` or `system_prompt_id` is better for custom prompts
- [ ] Other hook events usage patterns

## 🔧 PRIORITY FIX ORDER

**Critical (before first use):**
1. Create `hooks.toml` with correct format
2. Update hook response logic (empty for allow, JSON for deny)
3. Update tool names (read_file, write_file, edit)
4. Fix model key (active_model)
5. Update environment variable prefix (MYPROJ_ instead of VIBE_)
6. Update subagent marker (agent_type = "subagent")
7. Add skill_paths to config.toml

**Important (before testing):**
8. Update all documentation
9. Update guard.sh to match new tool names
10. Update scripts to use new env var prefix

**Nice to have:**
11. Test all 4 approval policies
12. Test hook retry behavior
13. Test skill loading with enabled_skills filter
