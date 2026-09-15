# Test contracts

`demo-contract.mjs` is a dependency-free production smoke contract. CI runs it after linting and a successful Next.js build. It verifies the root source and built routes, essential SOP drift product language, and the absence of obvious placeholder or secret material.

The checks validate user-visible capabilities rather than implementation-specific component names. Update the application and this contract together when copy or routing changes. Unit, accessibility, and browser end-to-end tests should complement this smoke gate.

Run with `node tests/demo-contract.mjs`.
