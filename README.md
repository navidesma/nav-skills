<p align="center">
  <img src="assets/nav-skills-logo.svg" alt="nav-skills" width="280">
</p>

# nav-skills

A consistent workflow for coding agents. Five skills help agents agree on direction, stay within scope, and avoid work that wastes tokens.

[Install on Windows](#install-on-windows) · [Skills](#skills) · [Benchmarks](#benchmarks) · [MIT License](LICENSE)

## Install on Windows

<img src="assets/windows.svg" alt="" width="18" height="18"> **Windows** · <img src="assets/powershell.svg" alt="" width="18" height="18"> **Windows PowerShell** · No administrator privileges required

The Windows manager installs and updates nav-skills and optional global `AGENTS.md` instructions for Codex, Claude Code, and OpenCode.

**1. Open Windows PowerShell and paste this command.** It downloads and opens the manager from this repository's `main` branch. The manager automatically fetches the latest skills and `AGENTS.md` variants for comparison. It writes to your agent profiles after you review and confirm the installation.

```powershell
irm https://raw.githubusercontent.com/navidesma/nav-skills/main/manager/Start.ps1 | iex
```

**2. Check the agent configurations you want to manage.** For a skills-only install, set **Instructions to install** to **Choose a variant**. To install `AGENTS.md` as well, select **Safe (recommended)** for each configuration you want to update. Use **Add folder** if your configuration is missing.

**3. Click Install / Update, review the affected files, and confirm.** Restart your agent to load the changes. Open the manager again whenever you want to update, or use **Refresh** while it is open.

![nav-skills Manager with a Codex profile selected and Safe instructions chosen](assets/windows-manager.png)

## Skills

| Skill | Purpose |
| --- | --- |
| [`consult`](consult/SKILL.md) | Explore ideas, challenge assumptions, and agree on a direction before making changes. |
| [`plan`](plan/SKILL.md) | Turn an agreed objective into an actionable roadmap with clear boundaries and completion criteria. |
| [`implement`](implement/SKILL.md) | Execute the agreed scope autonomously, consulting the developer when material decisions arise. |
| [`qc`](qc/SKILL.md) | Find and fix bugs, regressions, unintended side effects, and relevant edge cases introduced by the changes. |
| [`ship`](ship/SKILL.md) | Update relevant documentation, commit the intended changes, and push to the configured remote. |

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

## CLI and manual installation

Using the [skills CLI](https://github.com/vercel-labs/skills) with Node.js installed:

```sh
npx skills add navidesma/nav-skills -a codex -g
```

Select the skills you want to install. Omit `-g` to install them for the current project instead of globally.

Alternatively, clone this repository and copy the individual skill directories into your agent's skills directory. For Codex, use `~/.agents/skills/` for user-level skills or `.agents/skills/` in your project for project-level skills. Each directory must retain its `SKILL.md` file.

## Windows sync details

Claude Code loads the managed instructions through an `@AGENTS.md` import in `CLAUDE.md`.

Codex and OpenCode share `~/.agents/skills/nav-skills/<skill>` when OpenCode's
shared discovery is enabled. Otherwise OpenCode uses `skills/nav-skills/<skill>`
in its configuration directory. Claude Code uses `skills/nav-skills-<skill>` in
its own configuration directory. The skill's declared name still provides its
slash command, such as `/consult`. The manager lists copies from earlier install
locations when they may affect which skill the agent loads. Shared skills are
reviewed as one physical write with all affected profiles listed. Approved
replacements of custom files are backed up under
`%LOCALAPPDATA%\nav-skills\backups`. The adjacent `restore.json` records the
original path and SHA-256 hash for each backup.

Use **Review duplicates** when your managed copy is current, or open the regular
sync review when an install or update is pending. Opt in to permanently delete
the old copies listed in the review. This includes older or modified copies and
any extra files in those directories. The manager installs and verifies each
affected profile's replacement before deleting a copy. Copies that changed
after review, contain or are reached through filesystem links, or lack a
verified replacement stay in place. If the access check detects an open file,
the manager leaves the copy intact.

The manager covers global file layouts. An agent can also load project rules,
plugin skills, or additional sources configured in that agent. Restart the
agent after syncing to check its effective instructions and skills.

For development from a checkout, run `powershell.exe -NoProfile -STA -File .\manager\Start.ps1`.
The app uses local PowerShell and XAML, while synchronization still compares
against GitHub.

## Global AGENTS.md

Both versions carry the same core methodology for bounded autonomy, ambitious outcomes, scope discipline, engineering simplicity, proportional effort, continuous consultation, and verification. Either version works alongside the same nav-skills and your project-specific guidance.

| Version | Use | Policy |
| --- | --- | --- |
| [Safe (recommended)](public/AGENTS.md) | Recommended for general adoption. | Keeps live secrets out of Git. Follows the project's toolchain and release procedures. |
| [Controversial version](personal/AGENTS.md) | The author's original global V2 instructions, preserved verbatim at introduction. | Requires tracking project secrets in Git and sets personal toolchain and release defaults. |

### Install either version

1. Open your chosen file, download it, and copy it into your Codex home as `AGENTS.md`. The default destination is `~/.codex/AGENTS.md`. With a custom `CODEX_HOME`, copy it to that directory. Both variants already have the correct filename.
2. If you already have global guidance, back it up or merge the rules you want. Check for an `AGENTS.override.md` in the same directory, which takes precedence in Codex.
3. Start a new session and confirm it picked up the expected guidance. Keep repository-specific instructions in the project's own `AGENTS.md`. [Codex instruction discovery](https://learn.chatgpt.com/docs/agent-configuration/agents-md)

The skills install separately using the [CLI and manual installation](#cli-and-manual-installation).

### Security implications

Both files contain policy text. The Controversial version directs an agent to put live credentials, signing keys, and other secrets under Git tracking. Even in a private repository, anyone who can read the relevant history may recover those values. Copies can persist in clones, backups, and CI workspaces after the file is deleted. Exposure of a live secret generally requires revoking or rotating it. Choose Safe (recommended) for shared repositories and whenever credentials must stay outside version control.

### Maintaining both versions

Treat both variants as first-class. Apply changes to the shared methodology to both files in the same pull request and review the diff between them. Keep the intentional differences in credential handling, toolchain defaults, and publication policy.

## Benchmarks

Benchmark results will be published here.

## Inspiration

Inspired by the collaborative development approach of [Superpowers](https://github.com/obra/superpowers) and the practical engineering restraint of [Ponytail](https://github.com/DietrichGebert/ponytail), adapted into a lightweight, flexible workflow.

## Contributing

Suggestions and pull requests are welcome, especially improvements that make the skills clearer, more reliable, or more efficient in real-world development. Keep changes focused and avoid adding unnecessary workflow complexity.

## License

Distributed under the [MIT License](LICENSE).
