---
name: ship
description: Finalize the intended changes, update relevant documentation where necessary, commit, and push to the configured remote.
---

Finalize the current authorized changes for delivery.

- Review pending changes and identify the intended commit scope. Preserve unrelated work; ask only when the intended inclusion of changes is materially ambiguous.
- Update relevant documentation and project memory where necessary to accurately reflect the implementation. Avoid documentation audits, redundant updates, and unrelated changes.
- Honor applicable required checks and address delivery blockers proportionally. Reuse current relevant verification evidence; do not restart a full quality check or make unrelated improvements.
- Create meaningful Git commits following project conventions. Push to the configured intended remote and branch, then verify the push succeeded.
- Report commit hashes, push status, and any remaining blockers in TL;DR form.

Do not force-push, rewrite Git history, or start a release unless separately requested. Do not silently include changes outside the authorized delivery scope.
