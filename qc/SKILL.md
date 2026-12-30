---
name: qc
description: Detect and fix implementation defects, regressions, unintended side effects, relevant overlooked edge cases, and material gaps against the agreed objective.
---

- Review the implementation and changed code against the original intended outcome, agreed quality expectations, existing contracts, and supported workflows. Inspect surrounding code only as needed to assess impact.
- Identify and fix concrete bugs, regressions, unintended side effects, and credible overlooked edge cases attributable to the changes. Also identify material gaps between the implemented result and the agreed objective. Do not treat personal stylistic preferences or speculative improvements as defects.
- When the objective includes meaningful user-facing quality, inspect the actual result in its intended context. Passing technical checks does not prove that the agreed experience or quality has been delivered. Address clear in-scope shortfalls; consult on unresolved creative direction or consequential changes rather than starting an unsolicited redesign.
- Use targeted, appropriate verification and existing coverage. Add tests only when explicitly requested or essential for a high-risk change. Honor applicable required checks. Verify that fixes resolve the identified issues without introducing new regressions.
- Consult before a fix that requires a consequential decision or material scope expansion. Leave unrelated pre-existing issues and unnecessary refactoring alone. Stop when the scoped review and necessary verification are complete; do not repeat audits or equivalent checks without new evidence.
- Report issues found, fixes applied, verification, and remaining quality gaps or material limitations in TL;DR form. Distinguish verified behavior from subjective user acceptance. If no actionable issues are found, say so without inventing work.

Do not commit or push changes.
