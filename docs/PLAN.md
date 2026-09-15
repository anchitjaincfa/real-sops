# The Real SOPs — Product and Delivery Plan

## 1. Product thesis

The Real SOPs is an evidence-linked SOP reality-check and drift watchdog. It continuously compares what frontline teams actually do with what approved procedures say, then routes defensible, privacy-safe findings to the people who can fix behavior, documents, or process ambiguity.

The product is not an employee-surveillance scorecard and not an autonomous compliance judge. Every finding must be reproducible, tied to the exact interaction evidence and SOP clause, classified by what the evidence can support, and resolved through an auditable human workflow.

## 2. Initial customer and wedge

The initial ICP is a 50–1,000 seat support or operations organization in a regulated or high-cost environment with a mature ticketing platform, approved procedures, manual QA, frequent policy changes, and enough interaction volume for meaningful baselines.

The first wedge is refund and exception handling in customer support: explicit thresholds, observable actions, financial consequence, and a clear reviewer persona. The architecture remains domain-neutral for later use in onboarding, claims, trust and safety, healthcare operations, and back-office controls.

Primary buyer: VP/Head of Operations, Compliance, or Customer Support.
Daily user: QA/compliance reviewer or SOP owner.
Secondary user: team lead or process owner.
Protected subject: the frontline agent, whose identity is masked by default and whose work is never scored from weak evidence.

## 3. Success measures and guardrails

### Product outcomes

- Reduce time from policy drift to confirmed detection.
- Reduce manual sampling time while increasing coverage.
- Shorten time to resolve ambiguous or obsolete SOP language.
- Produce exportable evidence for internal controls and audits.

### Launch metrics

- Deterministic alert precision is at least 95% on an adjudicated holdout before alerting.
- Every finding has dual provenance: SOP clause span and interaction span.
- All model-bound text passes redaction first.
- Every state-changing action produces an append-only audit event.
- Replay is idempotent for the same tenant, ruleset, source, content hash, and versions.
- Automated RLS tests show no cross-tenant access.
- First useful finding within one business day after integration and activation.

### Explicit non-goals

- Automated employee discipline, ranking, or performance scoring.
- Opaque AI risk scores without reviewable evidence.
- Automated changes to approved SOPs.
- Real-time call intervention.
- Broad BI replacement or workforce monitoring.

## 4. Evidence and classification contract

Every evaluation yields one of four classifications:

1. **Behavior deviation** — reliable evidence shows violation of a clear active clause.
2. **Document drift** — repeated defensible practice conflicts with or outgrows a clear clause.
3. **Process ambiguity** — evidence supports multiple interpretations, or the SOP is underspecified.
4. **Insufficient evidence** — required evidence is absent, redacted, unavailable, or too weak.

Insufficient evidence is not a negative finding. Ambiguity routes to the SOP owner, never to frontline enforcement.

Evidence tiers:

- **Tier 1 — deterministic:** explicit thresholds, required/forbidden actions, structured fields, and exact temporal or numeric rules. Only Tier 1 may alert, after the rule/ruleset demonstrates at least 95% precision.
- **Tier 2 — semantic:** model-assisted interpretation. Always unconfirmed and review-only; never directly alerts or scores an agent.
- **Tier 3 — guidance:** coaching suggestions and exploration. Unscored, non-enforcement, excluded from compliance metrics.

Agent identity is masked by default. Unmasking is permissioned, purpose-limited, and audited.

## 5. Scope by horizon

### Now — production-quality vertical slice

1. Authentication, tenant membership, and role-based access.
2. Tenant settings, including severity tolerances.
3. SOP ingestion, versioning, clause segmentation, approval, activation, supersession.
4. Interaction ingestion with external IDs, metadata, structured facts, and redacted content.
5. Deterministic rules for thresholds, required actions, forbidden actions, and evidence presence.
6. Versioned rulesets and tenant/ruleset-scoped lifecycle: draft, active, contested, quarantined, retired.
7. Idempotent evaluation queue keyed by source/content/ruleset/version hash.
8. Four classifications with severity, evidence quality, and dual provenance.
9. Findings inbox filters for status, classification, severity, SOP, rule, team, and time.
10. Finding detail with side-by-side clause and interaction evidence.
11. Human adjudication: confirm, reject, mark ambiguous, request evidence, resolve.
12. Reviewer notes and immutable resolution history.
13. Drift dashboard using trailing 90 days or latest 100 eligible observations.
14. Beta-binomial rates with Jeffreys prior and credible intervals.
15. Configurable severity thresholds and notification routing.
16. Append-only audit log and export.
17. Mandatory pre-model redaction, retention metadata, masking, and access audit.
18. Circuit breakers, retries, dead letter, version capture, and replay.
19. Demo workspace around a realistic refund SOP.
20. Responsive accessible UI with empty, loading, error, and permission states.

### Next

- Zendesk, Intercom, Salesforce, Slack, Drive, and Confluence connectors.
- Scheduled sync, connector health, deletion propagation, and source permissions.
- Semantic Tier 2 candidate detection and reviewer calibration.
- SOP contradiction detection and proposed redlines.
- Rule test bench and historical shadow mode.
- Reviewer assignment, SLAs, comments, and bulk triage.
- Segmentation by product, queue, geography, channel, and policy version.
- Webhooks, email/Slack digests, and escalation policies.
- SAML/SSO, SCIM, custom roles, and legal hold.
- Precision dashboards by rule, export API, warehouse sync, multiple languages.

### Later

- Voice transcription with timestamped provenance.
- Customer rule DSL and no-code compound policies.
- Process mining and upstream root-cause suggestions.
- Controlled SOP change proposals and approvals.
- Privacy-preserving cross-workspace benchmarks.
- Private model deployment and regional residency.
- Continuous-control packages and policy-change simulation.
- Tier 3 coaching isolated from compliance workflows.

## 6. Information architecture

Public routes: `/`, `/security`, `/sign-in`.

Application routes:

- `/app` overview and onboarding.
- `/app/findings` and `/app/findings/[id]` for triage/adjudication.
- `/app/sops`, SOP detail, and immutable version detail.
- `/app/rules` and rule detail for lifecycle, precision, and tests.
- `/app/interactions` and detail for redacted source objects.
- `/app/drift` for credible-interval trends.
- `/app/reviews` for assignments.
- `/app/audit` for exploration/export.
- `/app/settings/members`, `integrations`, `privacy`, and `notifications`.

## 7. Core workflows

### Activate an SOP

Upload/create → immutable version and clauses → review segmentation → define rules → test/shadow → approve SOP and ruleset → activate atomically → audit.

### Evaluate an interaction

Ingest idempotently → redact → derive facts → capture code/model/prompt/redaction versions → evaluate deterministic rules → store spans → classify → update drift → review or policy-permitted alert.

### Review a finding

Inspect side-by-side spans and versions → confirm/reject/mark ambiguous/request evidence → optionally contest rule → append adjudication and audit → update calibration.

### Contest a rule

Contest within tenant/ruleset → immediately stop alerting → quarantine pending owner review → preserve historical findings → revised rule gets a new version and requalifies in shadow mode.

## 8. Statistical model

For each tenant, SOP/rule, and segment, use the trailing 90 days capped at the latest 100 eligible adjudicated observations. With deviations x among n observations:

`p ~ Beta(x + 0.5, n - x + 0.5)`

Show posterior mean and credible interval. Do not label drift below minimum evidence. Tenant warning/critical tolerances apply to posterior probability or interval criteria, not raw model scores. Tier 2 candidates never enter enforcement metrics.

## 9. Architecture summary

- Next.js App Router and TypeScript.
- Supabase Postgres, Auth, Storage, and RLS as durable tenant boundary.
- Background workers with outbox/queue contract.
- Pure versioned deterministic evaluator.
- Optional model gateway only after mandatory redaction; models cannot change enforcement state.
- Structured telemetry, audit events, replay, dead-letter handling, circuit breakers.
- Vercel for web; queue-capable worker runtime as scale requires.

See `docs/ARCHITECTURE.md`.

## 10. Delivery milestones and Claude reviewer gates

### M0 — evidence, plan, risks
Deliver source brief, plan, threat model, architecture, success criteria. Claude challenges ICP, false positives, scope, and safety; all critical objections resolved.

### M1 — foundation
Deliver private repo, CI, shell, design system, migration, RLS, seed, environment contract. Claude reviews isolation, invariants, secrets, accessibility.

### M2 — SOP and interaction domain
Deliver registry, clauses, redacted ingestion, rule engine, idempotent jobs. Claude traces provenance and attacks retry/version behavior.

### M3 — findings and adjudication
Deliver inbox, detail, four classifications, evidence, adjudication, quarantine. Claude verifies weak evidence cannot become punitive and transitions are audited.

### M4 — drift and operations
Deliver Bayesian metrics, alert eligibility, notifications, audit explorer, replay controls. Claude checks statistics, calibration, and failure modes.

### M5 — hardening and deployment
Deliver unit/integration/RLS/E2E tests, headers, limits, observability, Vercel, runbook. Claude performs blocking release review.

Every milestone loops: implement → automated checks → Claude diff/evidence review → fixes → rerun → record decision.

## 11. Test strategy

- Unit: clause addressing, rules, redaction, hashes, classification, posteriors.
- Property: determinism and evidence-span bounds.
- Database: constraints, lifecycle, append-only protection, tenant isolation.
- Integration: activation, retry, generation, adjudication, quarantine, audit.
- E2E: seeded refund workflow through confirmed resolution.
- Security: cross-tenant access, role escalation, storage, replay, secrets.
- Accessibility: keyboard, focus, labels, contrast, axe.
- Reliability: retry storms, duplicate events, unavailable models, dead-letter replay.
- Calibration: adjudicated holdout precision per rule before alerting.

## 12. Definition of done

Release requires:

- reviewed private source, migrations, seed, tests, and operating docs;
- clean migrate/seed from empty state;
- tenant isolation proven for all tenant tables;
- deployed seeded refund flow works end to end;
- exact dual provenance and full version metadata;
- Tier 2 visibly unconfirmed and unable to alert/score;
- contested rules stop alerting within tenant/ruleset while history remains;
- mandatory pre-model redaction;
- append-only exportable audit;
- idempotent retries and fail-safe circuit breakers;
- statistically correct Jeffreys-prior labels;
- lint, typecheck, unit, integration, build, E2E smoke pass;
- no unresolved critical/high issues in Claude release review;
- reachable production and preview URLs with usable UI states;
- deployment, rollback, incident, retention, and connector runbooks.
