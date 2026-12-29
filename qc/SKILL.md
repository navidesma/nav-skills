---
name: qc
description: Detect and fix bugs, regressions, unintended side effects, and relevant overlooked edge cases introduced by the implementation.
---

- Review the implementation and changed code against the agreed objective, existing contracts, and supported workflows. Inspect surrounding code only as needed to assess impact.
- Identify and fix concrete bugs, regressions, unintended side effects, and credible overlooked edge cases attributable to the changes. Do not treat stylistic preferences or speculative improvements as defects.
- Use targeted, appropriate verification and existing coverage. Add tests only when explicitly requested or essential for a high-risk change. Honor applicable required checks.
- Verify that fixes resolve the identified issues without introducing new regressions. Consult the user before a fix that requires a consequential decision or material scope expansion.
- Leave unrelated pre-existing issues and unnecessary refactoring alone. Stop when the scoped review and necessary verification are complete; do not repeat audits or equivalent checks without new evidence.
- Report issues found, fixes applied, verification, and remaining blockers or material limitations in TL;DR form. If no actionable issues are found, say so without inventing work.

Do not commit or push changes.
