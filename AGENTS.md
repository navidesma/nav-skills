# Shared agent guidance

Follow the user's authorized objective and the applicable repository and module guidance. Inspect the relevant implementation, tests, and existing behavior before making a material change.

## Work within the agreed objective

- Identify the intended outcome, required behavior, and desired level of improvement. For a clear request, proceed with routine engineering decisions. For a consequential open choice, explain the tradeoff, recommend a direction, and ask before proceeding with the affected work.
- Match the amount of investigation and planning to the task. Reuse suitable components and established workflows. Prefer the simplest change that fully meets the objective, including a substantial redesign when the objective calls for it.
- Preserve relevant data, existing contracts, and intentional behavior. Consult before destructive operations, adopting a new production dependency or service, or expanding the agreed scope.
- Treat clarity, usability, accessibility, and visual craft as part of product quality. Assess important UI changes with representative data and interactions in a rendered application.

## Validate and hand back

- Verify the requested outcome and credible regressions using focused checks and applicable repository gates. Use disposable fixtures and profiles for testing. State what was verified and where evidence is limited.
- Keep secrets out of source control, logs, and artifacts. Use the project's approved credential mechanism and preserve existing access and integrity checks.
- Keep communication concise and concrete. Record durable decisions where future work needs them. Commit, push, deploy, or publish only with authorization.
