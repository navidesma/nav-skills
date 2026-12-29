# nav-skills

A lightweight collection of agent skills for focused, efficient software development. Built around a simple idea: **think before acting, do what matters, and stop when the job is done.**

Originally created for my daily development workflow with Codex and T3 Code, these skills help coding agents make better decisions, avoid unnecessary changes, and stay aligned with the developer's intentions without sacrificing autonomy.

## Philosophy

- **Bounded autonomy:** Make routine technical decisions independently; consult the developer on consequential decisions.
- **Preservation by default:** If something works well, leave it alone. Not every improvement request needs a code change.
- **The smallest complete change:** Reuse existing code and platform capabilities before introducing new complexity.
- **Proportional effort:** Investigate and verify what matters. Avoid speculative engineering, unnecessary tests, and wasted tokens.
- **Concise communication:** Focus on decisions, recommendations, results, and blockers.

Higher reasoning effort should improve judgment, not expand the scope of work.

## Skills

| Skill | Purpose |
| --- | --- |
| [`consult`](consult/SKILL.md) | Explore ideas, challenge assumptions, and agree on a direction before making changes. |
| [`plan`](plan/SKILL.md) | Turn an agreed objective into an actionable roadmap with clear boundaries and completion criteria. |
| [`implement`](implement/SKILL.md) | Execute the agreed scope autonomously, consulting the developer when material decisions arise. |
| [`qc`](qc/SKILL.md) | Find and fix bugs, regressions, unintended side effects, and relevant edge cases introduced by the changes. |
| [`ship`](ship/SKILL.md) | Update relevant documentation, commit the intended changes, and push to the configured remote. |

## Installation

Using the [skills CLI](https://github.com/vercel-labs/skills) with Node.js installed:

```sh
npx skills add navidesma/nav-skills -a codex -g
```

Select the skills you want to install. Omit `-g` to install them for the current project instead of globally.

Alternatively, clone this repository and copy the individual skill directories into your agent's skills directory. For Codex, use `~/.agents/skills/` for user-level skills or `.agents/skills/` in your project for project-level skills. Each directory must retain its `SKILL.md` file.

## Usage

Invoke a skill in Codex by referencing its name with the `$` prefix.

```text
$consult I want to improve the settings UI. What actually needs to change?
$plan Turn our agreed direction into an implementation roadmap.
$implement Execute phase 1 of the approved roadmap.
$qc Review and fix regressions introduced by the implementation.
$ship
```

For longer implementation or quality-check tasks, use Codex's [Goal mode](https://developers.openai.com/cookbook/examples/codex/using_goals_in_codex) where supported, with a specific objective:

```text
/goal $implement Complete phase 1 of ROADMAP.md within its agreed scope.
/goal $qc Review the phase 1 changes and fix actionable regressions.
```

Use each example as a separate prompt. Invocation syntax may differ in other agents or clients.

## Workflow

```mermaid
flowchart LR
    C[Consult] --> P[Plan]
    P --> I[Implement]
    I --> Q[Quality check]
    Q --> S[Ship]
    I -. New decision .-> C
    Q -. New decision .-> C
```

This is not a mandatory pipeline. Use any skill independently, skip unnecessary stages, and revisit earlier decisions when new evidence warrants it. Simple, clear tasks can go straight to implementation or be handled with a normal prompt.

The plan is a living agreement. If a consequential decision arises during implementation, the agent should explain the issue, recommend a direction, and pause the affected work until the developer decides. Once agreed, it resumes without restarting unaffected work.

`qc` fixes scoped defects rather than performing a broad refactor. `ship` is an explicit delivery step that commits and pushes changes; invoke it only when you intend to publish those changes to the remote.

## Working with AGENTS.md

The skills work alongside your existing project and global instructions. Use `AGENTS.md` to establish lasting engineering principles, project constraints, validation requirements, and communication preferences. Use the skills to define the workflow for the task at hand.

The skills are instruction-only; they do not require a separate runtime or service. Their effectiveness depends on the agent's capabilities, reasoning, permissions, and adherence to instructions. They guide behavior rather than enforce it programmatically.

## Inspiration

Inspired by the collaborative development approach of [Superpowers](https://github.com/obra/superpowers) and the practical engineering restraint of [Ponytail](https://github.com/DietrichGebert/ponytail), adapted into a lightweight, flexible workflow.

## Contributing

Suggestions and pull requests are welcome, especially improvements that make the skills clearer, more reliable, or more efficient in real-world development. Keep changes focused and avoid adding unnecessary workflow complexity.
