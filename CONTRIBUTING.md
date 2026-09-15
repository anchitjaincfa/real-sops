# Contributing

The Real SOPs is an evidence-linked SOP reality-check and drift-watchdog product.

## Workflow

1. Create a focused branch from `main`.
2. Install dependencies with `npm install`.
3. Make a cohesive change and add or update tests.
4. Run `npm run lint`, `npm run build`, and `node tests/demo-contract.mjs`.
5. Open a pull request describing user impact, data or authorization changes, verification, and screenshots for UI changes.

## Product invariants

- Evidence and observed behavior remain distinguishable from approved SOP text.
- Drift findings have a severity, status, owner, evidence trail, and resolution.
- Approval and adjudication actions are explicit and auditable.
- Empty, loading, error, and narrow-screen states are part of each feature.
- Demo fixtures are deterministic, synthetic, and free of secrets.

Never commit `.env*`, credentials, production evidence, or customer data. Document migrations and rollback considerations for schema changes.
