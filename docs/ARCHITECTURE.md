# Architecture

## Context

The Real SOPs converts approved procedures and operational interactions into reviewable, evidence-linked findings. The system is intentionally asymmetric: deterministic evidence may alert after calibration, while semantic evidence can only create an unconfirmed review candidate.

## Trust boundaries

1. **Browser** — untrusted client input; authorization is never inferred from UI state.
2. **Application** — server actions and route handlers validate tenant membership and role.
3. **Database** — Postgres RLS is the final tenant isolation control.
4. **Connector** — inbound objects are authenticated, deduplicated, and source-identified.
5. **Privacy** — raw text is redacted before model or downstream analytics.
6. **Model** — output is untrusted, schema-validated, versioned, and cannot alert.
7. **Notification** — only eligible Tier 1 findings may create outbound alerts.
8. **Audit** — security and workflow events are append-only.

## Runtime components

- **Web:** Next.js App Router on Vercel; validated server mutations.
- **Identity/data:** Supabase Auth/Postgres; Storage uses tenant-scoped paths.
- **Ingestion:** adapters normalize, deduplicate, redact, and enqueue.
- **Evaluator:** pure deterministic engine over immutable SOP/ruleset versions.
- **Model gateway:** optional Tier 2 path behind redaction, allow lists, budgets, timeouts, and breakers.
- **Workers:** leased queue jobs, bounded attempts, transactional notification outbox.
- **Observability:** structured logs keyed by opaque IDs, never raw interaction text.
- **Audit/export:** immutable actor, request, entity, action, and minimal metadata.

## Data flow

### SOP path

Upload → tenant storage → document → immutable version → addressable clauses → ruleset authoring → test/shadow calibration → atomic activation.

Normalized hashes prevent duplicate versions. Activated or superseded versions are immutable. Revisions create new versions. Stable ordinals and locators preserve historical display after later activation.

### Interaction path

Authenticate connector event → deduplicate on tenant/source/external ID → redact → store redacted content and facts → content hash → idempotent evaluation job.

Raw payload retention is outside the core schema. Optional raw retention belongs in a separately permissioned encrypted vault with short TTL and no model access.

### Evaluation path

Load active immutable SOP/ruleset → evaluate → transactionally write finding and exact spans → record versions/audit → update queue.

Idempotency covers tenant, source object, content hash, SOP/ruleset, evaluator, prompt, model, and redaction versions. Failures use bounded backoff and terminal dead-letter state. Circuit breakers fail closed: uncertainty never emits an alert.

### Review path

Reviewer sees masked subjects and dual provenance → append adjudication → controlled status update → audit. Reversal creates a new adjudication.

Rule contests are tenant/ruleset-scoped. Contested/quarantined status immediately removes alert eligibility while preserving history.

## Classification and enforcement

| Classification | Meaning | Can alert? |
| --- | --- | --- |
| behavior_deviation | clear procedure and reliable evidence show deviation | Tier 1 only after ≥95% precision |
| document_drift | repeated practice conflicts with clear document | no; SOP-owner review |
| process_ambiguity | multiple interpretations | no |
| insufficient_evidence | absent/unreliable evidence | no |

Tier 2 is always unconfirmed and review-only. Tier 3 is unscored and excluded from enforcement. Database constraints narrow alert eligibility to active calibrated deterministic Tier 1 rules.

## Tenant isolation and authorization

Every business table carries `tenant_id`. Roles: owner, admin, reviewer, SOP owner, viewer. Stable security-definer membership helpers avoid recursive membership policy evaluation.

- owner/admin: workspace, membership, integrations;
- owner/admin/SOP owner: SOPs, versions, clauses, rulesets, rules;
- owner/admin/reviewer: adjudication and review notes;
- service role only: ingestion, jobs, model runs, notification outbox;
- members: scoped reads; sensitive fields live outside member-readable tables.

Service-role keys never reach browsers. Storage mirrors membership and tenant path policies.

## Core invariants

- Tenant IDs never change.
- Activated versions, clauses referenced by findings, adjudications, evidence, attempts, and audit events are immutable.
- One active SOP version per SOP and one active ruleset per context.
- Activated rules are revised by creating a new version.
- Findings retain SOP, clause, rule, ruleset, evaluator, redaction, prompt, and model provenance.
- Reviewable findings have both SOP and interaction evidence.
- Semantic findings remain unconfirmed and cannot notify.
- Contested/quarantined rules cannot alert.
- External ingestion and evaluation keys are tenant-unique.
- Model-bound text has a persisted redaction version.
- Audit rows cannot update or delete through application roles.

## Statistical drift

Eligible observations are adjudicated Tier 1 evaluations from trailing 90 days, capped at latest 100. With x confirmed deviations and n eligible observations:

`posterior = Beta(x + 0.5, n - x + 0.5)`

Display posterior mean and credible interval. Low sample sizes become insufficient evidence. Tenant tolerances apply to posterior criteria. Tier 2 and rejected findings cannot trigger drift alerts.

## Privacy and model safety

Redaction removes/tokenizes configured PII and records policy/version before model invocation. Prompts receive minimum necessary spans. Prompt/response schemas are versioned and provider retention disabled where possible. Logs contain hashes and opaque IDs. Unmasking is permissioned and audited.

Prompt injection in SOPs/interactions is data, never instruction. Fixed system prompts, strict schemas, size limits, normally no tools, and output validation constrain the gateway.

## Reliability and operations

- Transactional job result, finding, evidence, and outbox.
- Worker leases, heartbeat, bounded retry.
- Idempotent ingestion/evaluation.
- Per-tenant/provider circuit breakers and budgets.
- Audited dead-letter replay.
- Migration checks and point-in-time recovery.
- Correlation IDs across the lifecycle.
- SLOs for lag, success, queue age, delivery.
- Forward migrations; deployment rollback never mutates immutable history.

## Deployment

Vercel hosts web and short server endpoints. Supabase hosts Auth/Postgres/Storage. Long workers move to a queue-capable runtime. Preview deployments use isolated preview data; production credentials exist only in production environment.

Required secrets are in `.env.example`. Public Supabase values are browser-safe only with RLS. Service role, connector, model, and signing secrets are server-only.

## Verification gates

- Migration applies to an empty database.
- RLS tests attempt cross-tenant read/write on every table.
- Constraints prove Tier 2 and quarantined rules cannot alert.
- Duplicate delivery yields one logical evaluation.
- Historical evidence spans remain renderable.
- Model calls receive redacted input and logs omit source text.
- Seeded refund interaction flows through adjudication and audit export.
