# Security policy

## Reporting a vulnerability

Do not disclose suspected vulnerabilities in a public issue. Use GitHub's **Security!’ Report a vulnerability** flow or contact the repository owner privately. Include the affected route or component, reproduction steps, impact, and suggested mitigation.

## Security expectations

The Real SOPs handles operational evidence that may contain sensitive company information. Production changes must:

- keep credentials and service-role keys out of client bundles and repository history;
- enforce authorization server-side and apply least-privilege database policies;
- avoid logging evidence bodies, tokens, or personally identifying data;
- validate uploads and all untrusted input;
- preserve an auditable record for drift adjudication and administrative changes;
- update dependencies promptly when a supported security fix is available.

Demo data must be synthetic and contain no real customer information.
