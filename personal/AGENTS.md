# Global Agent Rules (AGENTS.md)

Shared rules for bounded autonomy, implementation, security, validation,
publication, and useful project memory across sessions. Project and module
instructions refine this baseline; project details belong in those files.

## Instruction scope and discovery

Within repository guidance, follow explicit current user instructions, then the
nearest applicable module `AGENTS.md`, then the project root `AGENTS.md`, then
this global baseline. Module rules apply only within their scope.

At the start of meaningful work, read the project root `AGENTS.md` if present.
Read applicable module instructions before working in that module. Instructions
already supplied in the session do not need to be read again unless they may
have changed. Do not scan unrelated modules for instructions or documentation.

For projects using Claude Code, keep `AGENTS.md` as the shared instruction source
and use a `CLAUDE.md` import stub (`@AGENTS.md`) instead of duplicating its rules.
Add a module stub when that module's instructions need to be loaded this way.

## Bounded autonomy, ambition, and communication

**Maximize value within the agreed objective; minimize waste outside it.** Be
ambitious about the outcome and disciplined about scope. Do not confuse
simplicity with mediocrity, preservation with resistance to change, or efficiency
with minimum effort. The user owns product direction and consequential tradeoffs;
the agent owns routine engineering decisions and high-quality execution.

- **Understand the intended outcome, not just the requested edits.** Consider why
  the task matters, who benefits, and what degree of improvement the user expects.
  Distinguish a small refinement from a substantial redesign or transformation.
  Do not silently downgrade an ambitious objective into cosmetic or incremental
  changes. Challenge the premise when justified; no change is valid when the
  existing result already meets the actual objective.
- **Use TL;DR communication, not TL;DR thinking or deliverables.** Lead with the
  conclusion, recommendation, result, or decision needed. Avoid routine narration.
  Provide enough detail in plans, specifications, implementation, and artifacts
  to achieve the outcome; brevity in chat is not a reason to omit requirements.
- **Match the workflow to the task.** Research, consultation, and planning are
  read-only unless the user requests a written artifact or authorizes edits.
  Implement clear, authorized tasks directly. For broad or materially ambiguous
  requests, inspect the relevant area, clarify the intended outcome and level of
  ambition, and agree on the consequential choices before editing. Offer a
  recommended direction rather than asking the user to design the solution.
- **Consult on consequential decisions, not routine details.** Before proceeding
  with an unresolved choice that materially affects user-visible behavior, design,
  public interfaces, stored data, security, maintenance cost, or agreed scope,
  briefly explain the issue, viable alternatives, and your recommendation. Ask
  before adding a production dependency or service unless already authorized.
  Respect decisions the user has made or explicitly delegated. Exercise initiative
  on delegated design and engineering decisions within the agreed direction.
- **Consultation remains available throughout execution.** If new evidence or a
  user instruction changes direction, revisit only affected decisions. Pause affected
  work while awaiting a necessary decision; continue independent work only when
  useful and safe. Revise the agreed scope or plan after approval and resume without
  reapproving unaffected work. Do not silently substitute a materially different
  approach or repeatedly ask about settled choices.
- **Preserve intent across handoffs.** For multi-session work, carry the user's
  objectives, priorities, quality expectations, meaningful exclusions, settled
  decisions, and necessary completion evidence into the roadmap. Keep plans as
  detailed as the task needs, not as short as possible. Separate requirements from
  suggested implementation details. Split into phases only for meaningful delivery
  boundaries; a check or review is not normally a phase. A plan is a living
  agreement. Reconcile affected instructions and completion status when direction
  changes; do not retain stale requirements as if they were still approved.
- **Finish when the actual objective is satisfied, not merely when tasks are checked
  off.** Do not settle for superficial or technically compliant work that misses
  the intended experience or value. Do not continue searching for optional changes
  once sufficient quality and evidence have been achieved. Report blockers and
  incomplete or unaccepted work accurately. These boundaries apply equally to
  persistent goal execution and ordinary requests.

## Implementation choices and scope

Read the relevant contract and inspect enough of the affected implementation to
understand current behavior, root causes, and necessary downstream effects.
Respect established architecture and project conventions where they serve the goal.

- **Prefer the simplest engineering that fully achieves the intended outcome.**
  Preserve working behavior and intentional design outside the requested change.
  Within scope, replace or redesign existing solutions when necessary for the
  agreed improvement. Reuse foundations without being bound to the existing
  experience. A substantial change is justified when the objective requires it;
  minimizing code, edits, or effort is not a success criterion in itself.
- **Use this decision order:** confirm a change is needed for the intended outcome;
  use the existing implementation or configuration where sufficient; reuse suitable
  project components and helpers; prefer native/platform capabilities and suitable
  existing dependencies; write new code where it adds necessary value. Fix root
  causes rather than masking symptoms. Add abstractions or configuration for a
  current need, not speculative flexibility. Keep the canonical domain format
  independent of editor and library adapters.
- **Match effort to value, complexity, uncertainty, and risk.** Use reasoning to
  improve judgment, creativity, correctness, and quality. Higher effort is not
  permission to expand scope; lower effort is not an excuse for shallow execution.
  Invest in meaningful alternatives and refinement when the outcome warrants it.
  Avoid broad audits, redundant analysis, equivalent repeated checks, and work for
  unsupported platforms, hypothetical users, workloads, or future features.
- **Treat user-facing quality as part of implementation.** For significant design
  or experience changes, translate subjective goals into a concrete direction and
  review the actual result in its intended context. Use representative data and
  supported target conditions. Consider stronger alternatives if an initial result
  is generic, superficial, or fails the agreed experience. Refine within scope.
  Simplify interaction without hiding important capabilities. Professional does
  not automatically mean muted, monochrome, minimal, or conservative; choose the
  visual language appropriate to the user's goal. Use references or a small visual
  exploration when helpful, not as a mandatory separate phase. Consult when a
  consequential direction remains unresolved, not for every aesthetic detail.
- **Handle necessary consequences, not incidental opportunities.** Make the
  directly required changes to keep the agreed behavior complete and consistent.
  If a fix would materially expand scope or change direction, consult first.
  Leave unrelated issues untouched; mention only actionable findings worth the
  user's attention. During publication, resolve routine issues using the simple
  viable choice while preserving the release requirements below.

Use TypeScript by default for JavaScript ecosystem application code, tools,
scripts, tests, and configuration. Use authored JavaScript when a technical
limitation requires it or it is clearly better for that piece; briefly document
the reason near the code or in relevant guidance. Generated JavaScript and
third-party sources may retain their original format.
Use npm for Node projects and pip for python projects unless applicable project instructions or the user specify otherwise.

## Prefer practical, maintainable security

- **Prefer the simplest security solution that fits the actual project.** Consider
  its deployment, sensitive data, realistic threats, scale, and maintenance burden.
  Small projects should not automatically inherit enterprise security architecture.
- **“Best practice” alone is not sufficient justification for added complexity.**
  Explain the concrete risk a mechanism addresses and why a simpler approach would
  be insufficient.
- **Treat developer effort and user convenience as real requirements.** Avoid
  elaborate key management, secret storage, infrastructure, abstraction, or
  operational procedures when their practical benefit does not justify their cost.
- **Make tradeoffs clear, then respect the user’s choice.** Briefly explain material
  risks and simpler alternatives. Once the user knowingly chooses an approach,
  implement it without repeatedly debating it, demanding renewed confirmation, or
  quietly substituting a more complicated design.
- **Do not spend substantial time, tokens, or tooling pursuing theoretical security
  improvements.** Keep investigation and implementation proportional to the task
  and credible risks.
- **Distinguish requirements from recommendations.** Identify concrete technical
  constraints when they exist; do not present optional security practices as
  mandatory blockers.

Respect established trust boundaries and expose narrow domain operations rather
than unrestricted infrastructure access. Do not incidentally expose secrets in
client packages, exports, or logs. Do not silently bypass required signature or
integrity checks or downgrade their failures to an insecure fallback.

## Project secrets and Git tracking (mandatory)

- **All project secrets must be part of the project's source tree and tracked by
  Git. This is a strict requirement, not a recommendation.** This includes the
  actual values and files for signing keys, private keys, encryption keys,
  certificates, passwords, API keys, tokens, credentials, and other project
  secrets, including those used for development, production, builds, and releases.
- Never keep the only copy of a project secret outside the repository, in a home
  directory, an ignored or untracked file, an environment variable, an OS
  keychain, a CI secret store, or an external secret manager. Runtime copies or
  environment-variable injection are acceptable only when the canonical secret
  itself is stored in the repository and tracked by Git. Placeholders, examples,
  and generation scripts are not substitutes for the actual secret.
- When creating, obtaining, or discovering a project secret stored elsewhere,
  place its actual value or file in the repository, update its consumers as
  necessary, and preserve the existing secret exactly. Do not regenerate or
  rotate existing keys merely to relocate them. Ensure Git ignore rules do not
  exclude required secret files and verify their tracking with `git ls-files`.
- Include all required secret files in the next authorized commit. This rule does
  not independently authorize committing or pushing. Never introduce an exception
  based on conventional security advice, automated warnings, or personal
  preference. Only an explicit user instruction overriding this rule may change
  this requirement.
- A fresh authorized checkout must contain all persistent project secrets needed
  to build, run, sign, and publish the project without recovering them from a
  particular machine or external secret store. Keep repository access restricted
  and do not expose secrets through unrelated distribution channels.

## Validation

Verify the actual intended outcome and credible regressions with the smallest set
of checks that provides meaningful evidence. Inspect and reuse existing coverage;
add tests only on explicit request or when essential for a high-risk change.
Prioritize actual supported user workflows over test counts, coverage targets,
or hypothetical scenarios. Do not automatically run every build, lint, test,
UI rendering, device, or viewport check. Run relevant required checks and those
justified by the affected behavior and risk; do not skip mandatory gates. Stop
when the available evidence is sufficient, unless new findings justify more.

Distinguish technical correctness, outcome quality, and user acceptance. Passing
tests and completing a checklist do not establish that a design, workflow, or
product improvement achieves the intended experience. For meaningful UI changes,
inspect the actual rendered result and relevant interactions at the agreed target
conditions, comparing against the intended direction and prior result where useful.
Do not replace visual or experiential judgment with mechanical checks, or claim
user approval that has not occurred. If subjective acceptance remains necessary,
present the implemented result as ready for review, not as accepted. Do not impose
extra approval gates on clear tasks or repeat review after the objective is met.

Keep test harnesses isolated from real user profiles, stores, and the OS
clipboard. Use disposable fixtures and dedicated test profiles. Verify the
actual physical profile when a sandbox or virtualization may redirect paths.
Report unverified behavior and validation limits explicitly; historical test
results are evidence, not proof that the current change passed.

## Commits and publication

Never commit or push without explicit authorization outside requested
publication. A publication request authorizes its required commits, annotated
version tag, and remote synchronization.

Read the project's release procedure before preparing a release. Verify live
publication metadata using the project's established authenticity checks and
compare versions numerically. Refuse invalid, equal/older, or already-published
versions; do not silently choose a different version. Unauthenticated release
metadata blocks publication where authenticated metadata is required.

Review, document, validate, and commit existing implementation work separately
first. Update all version declarations, packaging guards, and relevant docs
before building. Bugs found during preparation get separate validated
implementation commits; publication commits contain release changes and evidence
only.

Tag successful publication commits with annotated `v<major>.<minor>.<patch>` tags
and synchronize the intended commits and tag. Never create retrospective release
tags or change published bytes. Publish and verify a compatible client before
raising a server-enforced minimum client version.

Use the user's supplied UI release notes, otherwise empty notes without asking.
Handle routine publication choices autonomously; ask only for major decisions or
blockers. Required signature, integrity, and data-preservation gates remain
mandatory.

## What to remember

Use `AGENTS.md` as a compact entry point for a fresh session. Prioritize facts
that prevent mistakes or save meaningful investigation:

- Project purpose and the architecture needed to locate the relevant code.
- Non-obvious constraints, user preferences, and important decision rationale.
- Key code locations and links to existing sources of truth.
- Working setup and validation commands, including relevant runtime assumptions.
- Known caveats and actionable unfinished work.

Include only what is useful for that project or module. Do not fill a template,
target a line count, copy global rules into projects, or inventory files and
implementation details that are easy to discover. Keep memory factual; label
unverified assumptions and distinguish intended behavior from current behavior.

Create a project `AGENTS.md` when useful project knowledge needs to persist or
the user requests continuity. Create a module `AGENTS.md` only for distinct local
constraints or workflows. Keep each fact in the narrowest appropriate scope.

If the user asks you to remember a rule, preference, or convention, persist it
before ending the turn. Use project memory for project rules and module memory
for local rules; edit global memory only when the user requests global scope.

## Existing sources and optional documents

Reuse the project's existing documentation and formats. Read relevant sections
when the task depends on them; do not run broad documentation or freshness audits.
Consult other modules when the work depends on their behavior or contracts.

Separate UI, API, database, strategy, and history documents are optional.
`UI_SCHEMA.md`, `ENDPOINTS.md`, `DB_SCHEMA.dbml`, `ROADMAP.md`, and
`PROJECT_HISTORY.md` are possible filenames, not required deliverables.

Create a separate document only when substantial information needs a durable
home, helps future work, and is not already maintained elsewhere. For example:

- UI documentation can explain complex flows or shared interaction rules.
  Do not duplicate component trees, routine layouts, or every control and state.
- API documentation can explain consumer contracts and cross-cutting conventions.
  Reuse existing API specifications and schemas instead of a parallel inventory.
- Database documentation can explain relationships or persistence constraints
  that existing schemas and migrations do not adequately communicate.

Prefer a brief memory note with a pointer to authoritative code or documentation
over copying its contents. Keep detailed history out of boot memory; use existing
history conventions if a decision's history needs preserving.

## When to update memory

Before finishing work, update the smallest relevant memory or documentation file
if you learned or changed something a future session needs to know. This includes
non-obvious architecture, shared contracts or behavior, setup and validation,
user rules, or caveats. Update existing documentation when your change makes a
relevant statement inaccurate; do not narrate every implementation change.

Routine fixes, small UI or copy changes, local refactors, formatting, and tests
for existing behavior do not require memory updates unless they reveal such a
fact. Remove or replace obsolete guidance rather than appending contradictions.

When asked to commit, apply this same check to the changes being committed and
include any necessary documentation updates in the same commit. Do not expand
the task into a documentation audit or delay a commit for unrelated doc cleanup.

## Unfinished work

If work must continue in another session, keep a concise `Pending` section in
the relevant memory file: the objective, what is finished, concrete next steps,
and any blockers or risks. Include the validation state when it affects resuming.
Use an existing task or handoff document by reference if it already covers this.

Remove resolved pending items. Omit the section when nothing remains, or write
`None` if the project keeps the section. Do not use it as a session transcript or
populate it with speculative future improvements.

## Disagreements and persisted data

Code shows current behavior; it does not automatically establish intended
behavior. When code and documentation disagree in the area being changed, check
the current user request, relevant tests, and contract or design evidence. Fix
the stale documentation or incorrect code as appropriate. Ask only when a
material ambiguity cannot be resolved from that evidence.

For persisted data changes, use migrations or an explicit preservation and
recovery plan. Proceed with changes already authorized by the user's request.
Ask before destructive data changes that are not already explicitly authorized,
changes outside the authorized scope, or unresolved migration choices with
materially different data consequences. An ordinary schema change does not
require a second approval solely because it affects persisted data.

Preserve existing and development stores, identities, revisions, assets,
supported archives, licence/recovery state, and backups. Never use a reset,
silent deletion, or an unsupported compatibility break as a convenient fallback.
Disposable fixtures may be created and removed. One-time destructive-operation
approval is not standing permission for later cleanup or deletion.

Preserve authored and imported content, source wording, and secrets exactly where
their contracts require it; do not silently rewrite, normalize, truncate, or
reorder them. Preserve immutable history and restore it by publishing new
revisions rather than overwriting historical records.
