# Database migrations

Migrations are **forward-only** changes to the database schema. They must be safe for zero-downtime deployments.

## Principles

- **Never edit an applied migration.** Once deployed, a migration is immutable. Create a new one to fix it.
- **Small steps.** One logical change per migration. If you're adding a column with a default and an index, consider splitting them.
- **Expand, then contract.** To remove a column, first deploy a migration that removes its usage from code, then deploy a schema migration that removes the column.
- **Test rollback.** Every migration should have a rollback plan (though rare in practice, we document it).

## Zero-downtime changes

| Change | Safe? | Method |
|--------|-------|--------|
| Add nullable column | ✅ Yes | Add column; no downtime |
| Add NOT NULL column | ❌ No | Add nullable → backfill → NOT NULL constraint (3 migrations) |
| Add index | ✅ Yes (Postgres) | Use `CONCURRENT` to avoid locking; `CREATE INDEX CONCURRENTLY` |
| Remove column | ✅ Yes | Remove from code first; deploy code; then deploy migration |
| Rename column | ⚠️ Careful | Requires code change to handle both names during transition |
| Change column type | ❌ No | Add new column → backfill → update code → drop old (multiple migrations) |

## Migration file format

Migrations are SQL files in `migrations/` directory, named `<timestamp>_<description>.sql`:

```sql
-- Migration: Add refresh token support to auth tokens
-- 2026-12-03_add_refresh_token_support.sql

BEGIN;

-- Step 1: Add new columns (nullable)
ALTER TABLE auth_tokens
  ADD COLUMN refresh_token_hash VARCHAR(255) NULL,
  ADD COLUMN refresh_expires_at TIMESTAMPTZ NULL;

-- Step 2: Create indexes
CREATE INDEX CONCURRENTLY idx_refresh_token_hash 
  ON auth_tokens(refresh_token_hash);

-- Step 3: Backfill (only if needed; most new columns don't need backfill)
-- UPDATE auth_tokens SET refresh_token_hash = ... WHERE refresh_token_hash IS NULL;

-- Rollback notes:
-- - Drop the new columns: ALTER TABLE auth_tokens DROP COLUMN refresh_token_hash, DROP COLUMN refresh_expires_at;
-- - Drop the index: DROP INDEX idx_refresh_token_hash;

COMMIT;
```

## Linting

Use Squawk to check migrations for common issues:

```bash
npx squawk-cli migrations/
```

It detects:
- Adding NOT NULL columns without defaults
- Removing columns used in code
- Missing indexes on foreign keys
- N+1 query patterns
- And many more

## References

- Queries: `queries.md`
- Postgres rules: `postgres-rules.md`
- Squawk: https://www.squawk.io/
- Timescale pg-aiguide: <!-- link: add -->
