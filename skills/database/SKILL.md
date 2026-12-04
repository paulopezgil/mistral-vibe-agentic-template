---
name: database
description: >
  Loaded when working on database schema, migrations, or queries. Used by Builder and Planner for context.
---

# Database Skill

This skill provides routing and reference files for database development.

| Task | Reference file | Scripts |
|------|-----------------|---------|
| Design migrations safely | `references/migrations.md` | `lint-migrations.sh` (pending stack) |
| Write efficient queries | `references/queries.md` | (none) |
| Use Postgres best practices | `references/postgres-rules.md` | (none) |

## Before you start

1. **Adding/modifying schema?** Read `references/migrations.md`. Migrations are forward-only, safe for zero-downtime.
2. **Writing queries?** Read `references/queries.md`. Avoid N+1; check `EXPLAIN` on large-table queries.
3. **Postgres rules?** Read `references/postgres-rules.md`. Use RLS, sensible types, constraints, indexes.

## Important

**The Planner gets no database MCP, or read-only only.** This prevents accidental schema changes during planning.

## Conventions

- Migrations are forward-only; never edit applied migrations
- Schema changes are in small steps (expand, then contract)
- Indexes are added deliberately with `CONCURRENTLY`
- Every migration includes a rollback note
- Queries are parameterized; never concatenate SQL
- Foreign key indexes are created for performance

## References

- ADR: `docs/adr/0004-...` (database design principles, pending)
- Research: `docs/research/skill-sources.md` (Supabase, Squawk, Timescale sources)
- Future: `docs/future/stack-decision.md` (database host choice)
