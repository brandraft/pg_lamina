# Self-Hosted Supabase + `pg_lamina`

This drop-in adds `pg_lamina` to any **self-hosted Supabase** stack (Docker Compose, Coolify, VPS, or Kubernetes) while preserving all built-in Supabase extensions (`pgvector`, `pg_cron`, `pg_net`, `pgsodium`, `supautils`, etc.).

> [!NOTE]
> **Supabase Cloud vs. Self-Hosted:** Managed Supabase Cloud only runs native extensions compiled into Supabase's official Nix image. Use this drop-in for **self-hosted Supabase** running PostgreSQL 17.

---

## Quick Start (Self-Hosted Supabase Docker Compose)

1. Copy the three files in this directory into your Supabase `docker/` folder (next to `docker-compose.yml`):
   ```sh
   cp deploy/supabase/Dockerfile.supabase \
      deploy/supabase/docker-compose.override.yml \
      deploy/supabase/99-pg-lamina-init.sql \
      /path/to/supabase/docker/
   ```

2. Build and start the `db` service with the override:
   ```sh
   cd /path/to/supabase/docker
   docker compose -f docker-compose.yml -f docker-compose.override.yml up -d --build db
   ```
   *(If your Supabase stack uses a specific `supabase/postgres:17.x` tag, pass `SUPABASE_POSTGRES_TAG=<tag>` in `.env`.)*

3. Connect as `supabase_admin` (the superuser role in Supabase) and verify:
   ```sh
   psql "postgresql://supabase_admin:${POSTGRES_PASSWORD}@127.0.0.1:5432/postgres" \
     -c "CREATE EXTENSION IF NOT EXISTS pg_lamina;" \
     -c "SELECT extversion FROM pg_extension WHERE extname = 'pg_lamina';"
   ```

---

## Calling `pg_lamina` from Supabase JS / PostgREST

In Supabase, the `postgres`, `authenticated`, and `anon` roles are **not** PostgreSQL superusers (`supabase_admin` is). Because `lamina.query(...)` currently requires superuser privileges:

- **Direct SQL / BI tools / backend jobs:** Connect as `supabase_admin`.
- **Frontend / `supabase.rpc(...)`:** Create a parameterized `SECURITY DEFINER` SQL function owned by `supabase_admin` and grant `EXECUTE` only to `authenticated` or `service_role` (never expose raw user-supplied SQL). See the commented template in [`99-pg-lamina-init.sql`](99-pg-lamina-init.sql).

Example from `supabase-js`:

```ts
const { data, error } = await supabase.rpc('analytics_event_summary', {
  p_region: 'west',
});
```
