# Read-only morning digests (overnight sessions, new deployments)

Two read-only checks that answer "did last night's Immy work land?" and "who created or changed
deployments?". They are Slack-only summaries. They never enqueue, rerun, or edit anything, and they
don't replace the post-session customer follow-up in SKILL.md.

## Common hard gates
0. **First action:** get an Immy token from environment variables that are already injected
   (`IMMYBOT_AAD_TENANT_ID`, `IMMYBOT_CLIENT_ID`, `IMMYBOT_CLIENT_SECRET`, `IMMYBOT_BASE_URL`). Check
   presence only; never print values. If auth is missing or the token fails, post a clear "auth
   unavailable, no digest produced" message and **stop**. Don't invent rows from memory.
1. **GET only.** No POST/PATCH/PUT/DELETE to target assignments, run endpoints, role assignments, or
   maintenance-session enqueue/rerun.
2. Never print `taskParameterValues`, passwords, API keys, tokens, or raw audit `newValues`/`oldValues`.
   If the useful fact is only in those fields, say "detail in Immy UI".
3. **Read health:** `healthy` (parseable rows or a proven empty window), `partial` (truncated, some
   lookups failed, HTML/junk), `failed` (auth missing or read errored). Post a green "nothing new" only
   on `healthy` with zero findings. Zero rows across the whole window gets a "possibly blind" warning.
   Never green-check a failed read.

## Overnight leftover sessions
- Build the watchlist from live sources (open tickets for named overnight work), not memory. Drop
  machines whose ticket is closed and say so.
- Resolve each hostname. A miss is "Unknown: computer unresolved", not "not in Immy".
- List maintenance sessions **per computer id** only; don't use an unscoped dump as the source of truth.
- Accept only structured session rows. HTML / error / junk means that host is `Unknown` and the digest
  is `partial`.
- Buckets only: `Failed`, `still Running/Pending`, `ApplyOnConnect waiting`, `no session in window`,
  `Unresolved (name miss)`. Don't report `offline`: a closed laptop in the morning is normal.
- Session `Passed` is **not** install-verified unless action-level results were read. Footer every post:
  "Session status only. Passed ≠ install verified."

## New-deployment digest (audit log)
- Window in the operator's time zone: for example 72 h on Monday, 24 h Tuesday–Friday.
- `GET /api/v1/audits/local/dx` with a DevExtreme `filter` on `dateTimeUtc >=` window start **and**
  `objectType = TargetAssignment`, sorted `dateTimeUtc desc`, `requireTotalCount=false`, `take=100`.
  Date strings are `MM/DD/YYYY HH:mm:ss` UTC.
- Keep `Create`, `Update`, `Delete`. Drop allowlisted service/operator user ids if your team keeps one.
  Drop rows with an empty `primaryKey` when a sibling row in the same second already has that key (Immy
  often writes a blank-key duplicate).
- For each remaining `primaryKey`, optionally `GET /api/v1/target-assignments/{id}` for target type,
  scope, and maintenance type/identifier. Budget the number of GETs. On 404 after a Delete, say
  `deleted`.
- Nightly maintenance sessions are noise; this digest is deployments only.
