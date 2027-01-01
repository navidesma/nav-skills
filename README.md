<p align="center">
  <img src="assets/nav-skills-logo.svg" alt="nav-skills" width="230">
</p>

# nav-skills

Give coding agents room to work within an agreed objective. Five independent skills and optional global instructions help agents stay focused and ask before changing direction.

[Product page](https://navidesma.com/projects/nav-skills) · [Installation and sync guide](docs/guide.md) · [MIT License](LICENSE)

## Install on Windows

Open **Windows PowerShell 5.1** and run the command below. It downloads and executes the [launcher](manager/Start.ps1) from GitHub `main`. Administrator privileges are unnecessary.

```powershell
irm https://raw.githubusercontent.com/navidesma/nav-skills/main/manager/Start.ps1 | iex
```

1. Check the discovered Codex, Claude Code, or OpenCode profiles you want to sync. Use **Add folder** for a missing profile.
2. For skills only, set the dropdown to **Choose a variant**. Pick **Safe (recommended)** to include global instructions.
3. Select **Install / Update**, review the affected files, and confirm. Restart your agent. Use **Refresh** to check for updates.

**Credential warning.** The **Controversial version** directs agents to track live secrets in Git. Credentials can remain exposed in history and clones after deletion. Use **Safe** to keep credentials outside version control. See the [compatibility and sync details](docs/guide.md#windows-sync-details).

![nav-skills Manager showing the discovered agent profiles and selected Safe instructions](assets/windows-manager.png)

## Skills

Pick the skill that fits the task. In Codex, invoke it with `$`, for example `$implement Fix the approved settings flow.`

| Skill | Use it to |
| --- | --- |
| [`consult`](consult/SKILL.md) | Resolve open decisions before making changes. |
| [`plan`](plan/SKILL.md) | Turn an agreed direction into a roadmap. |
| [`implement`](implement/SKILL.md) | Carry out the agreed work. |
| [`qc`](qc/SKILL.md) | Find and fix scoped defects. |
| [`ship`](ship/SKILL.md) | Commit and push the intended changes. |

## Benchmarks

In a 12-run benchmark, summed across three tasks, **nav-skills Low** used **55.33% fewer tokens**, cost **55.26% less at estimated API-equivalent rates**, and took **40.52% less summed run time** than **Vanilla High**. Vanilla Low was cheapest and fastest overall, and visual judgments varied by task. [Compare all four configurations](https://navidesma.com/projects/nav-skills#benchmark).
