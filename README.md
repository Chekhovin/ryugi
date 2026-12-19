<p align="center">
  <img src="assets/logo/artideck-wordmark-light.svg#gh-light-mode-only" width="240" alt="Artideck">
  <img src="assets/logo/artideck-wordmark-dark.svg#gh-dark-mode-only" width="240" alt="Artideck">
</p>

<h1 align="center">Artideck — Artifacts for Coding Agents. You Pick, They Build.</h1>

<p align="center"><i>Formerly Ryugi (流儀)</i></p>

<p align="center"><b>English</b> · <a href="README.zh-CN.md">简体中文</a></p>

<p align="center">
  <img src="docs/images/hero.webp" alt="A terminal asks Claude Code to mock up notification settings; three layouts stream onto the Artideck artboard, the user picks the recommended one and submits, the terminal receives q1 → b, and the built page appears next to the approved design, where the user presses Pass">
</p>

Ask a coding agent for a settings page and you get three paragraphs describing three layouts. You
read them, guess what they would look like, and type back "the second one, but with tabs".

With Artideck the agent draws the three layouts instead. They open side by side in your browser.
You click the one you want, pin a note on the part that's wrong, and the agent builds from that.
When it's done, the built page sits next to the layout you picked and you pass it or send it back.

Everything the agent draws is a plain file in your project. It opens from one local server, needs
no account, and becomes a link only when you publish it.

```bash
npx artideck install
```

If your agent is doing the install, paste this so it asks you before choosing:

```text
Install Artideck from https://github.com/Innei/artideck. Follow "Installing with an AI agent" in its README, and ask me which install I want before you run anything.
```

<p align="center"><sub>Works with <a href="https://artideck.dev/for/claude-code">Claude Code</a> · <a href="https://artideck.dev/for/codex">Codex</a> · <a href="https://artideck.dev/for/cursor">Cursor</a> · <a href="https://artideck.dev/for/gemini-cli">Gemini CLI</a> · <a href="https://artideck.dev/for/opencode">OpenCode</a> · <a href="https://artideck.dev/for/copilot-cli">Copilot CLI</a> · Pi · <a href="https://artideck.dev/for/antigravity">Antigravity</a> · Kimi Code · Qwen Code · Devin · Droid</sub></p>

<p align="center">
  <a href="docs/install.md">Harnesses</a> · <a href="docs/artifacts-cli.md">CLI</a> · <a href="docs/workflow.md">Full workflow</a> · <a href="https://artideck.dev/vs/claude-artifacts">vs Claude Artifacts</a> · <a href="https://artideck.dev">Artideck Cloud</a> · <a href="https://discord.gg/gfurvXWtx">Discord</a>
</p>

## What the agent can draw

Nine formats. The agent picks one when a picture answers faster than text, or when you ask for it.

### [Artboard](https://artideck.dev/formats/artboard)

**When there is more than one way it could look.**

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/artboard-dark.webp">
  <img src="docs/images/artboard-light.webp" alt="A choice group of three notification settings layouts on the artboard, the per-event grid marked Recommended and chosen, a sticky note with the reason, and the round bar reading 1/1 chosen with a Submit button">
</picture>

The agent draws each option side by side and marks the one it would choose, with a note saying why. You pick one per group, pin comments where you like, and Submit sends the round back.

### [Document](https://artideck.dev/formats/document)

**When the decision is structure, architecture or a tradeoff.**

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/document-dark.webp">
  <img src="docs/images/document-light.webp" alt="A design document for notification settings: an inline question answered with “a daily digest”, a link to the chosen board, and a margin comment from Claude Code marked Waiting on you">
</picture>

A design doc with the agent's open questions written inline and links to the boards it drew. Answer a question in place, comment on a sentence, or edit the text yourself. Your edits and the agent's merge while you both work.

### [Whiteboard](https://artideck.dev/formats/whiteboard)

**When the parts and arrows are still the question.**

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/whiteboard-dark.webp">
  <img src="docs/images/whiteboard-light.webp" alt="A whiteboard with the agent's delivery flow — Event, Queue, then Email digest, Push and In-app — and a box the user drew asking “Rate limiter?” with the agent's answer beside it">
</picture>

You both draw on it. Circle something you drew, ask about it, and the answer shows up next to your sketch.

### [HTML](https://artideck.dev/formats/html)

**When one thing needs tuning: a component, a type scale, a motion.**

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/html-dark.webp">
  <img src="docs/images/html-light.webp" alt="A test bench for the toggle switch spring: stiffness, damping and mass inputs, two toggles and a plotted settle curve with settle time and overshoot">
</picture>

A one-page bench with real controls. The values you set stay put when the agent rewrites the page.

### [Slides](https://artideck.dev/formats/slides)

**When you are going to present it.**

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/slides-dark.webp">
  <img src="docs/images/slides-light.webp" alt="A six-slide deck on notification settings: the statement slide “A daily digest by default, instant push only for what can't wait” on stage, the filmstrip below, and Present and Presenter mode in the header">
</picture>

The agent writes the deck in your light or dark look. Present it full screen, or in presenter mode with your notes and the next slide on your own screen. Click a slide to fix a word or move a block yourself.

### [Report](https://artideck.dev/formats/report)

**When the answer is numbers: commits per week, bundle size per release, a benchmark.**

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/report-dark.webp">
  <img src="docs/images/report-light.webp" alt="A report on Ryugi's growth: stat cards for npm downloads, releases and commits, then a star trend section with a Window slider set to 36 days over a Total stars line chart">
</picture>

Each data source is a script in the report's folder that prints JSON. The page draws stats, tables and charts from it, with sliders and toggles to slice the data. Refresh reruns the scripts on your machine. A comment can point at one row or one point on a chart.

### [Storyboard](https://artideck.dev/formats/storyboard)

**When you are making a product video: a launch film, a tutorial, a feature demo.**

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/storyboard-dark.webp">
  <img src="docs/images/storyboard-light.webp" alt="The storyboard editor for a nine-shot launch video: the shot list on the left, the monitor playing the first shot with its caption, and a multitrack timeline with captions, overlay, picture, voice, music and effects tracks">
</picture>

The agent writes the shots in order with what happens on screen and the voiceover, and the page plays it back with captions before anything is recorded. Then you cut it in the editor, on a multitrack timeline for captions, overlays, picture, voice, music and effects, and export it.

### [Table](https://artideck.dev/formats/table)

**When you have a list of records to decide on: issues to triage, eval runs, a release checklist.**

The agent keeps the rows and you make the calls. Columns are typed (text, number, select, person,
date, link) and live in `columns.json`; each record is one line in `rows.jsonl`. Change a cell or
a select and the totals and summaries recompute on the page. The agent reads which rows you
changed.

### [Verify](https://artideck.dev/formats/verify)

**When the work is built and you decide whether it matches.**

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/verify-dark.webp">
  <img src="docs/images/verify-light.webp" alt="A verify group with the approved per-event grid next to the built settings page, and Pass and Reject on the group label">
</picture>

The built page sits next to the design you approved. Pass it, or reject it and say what's off.

What a screenshot can't show goes in a verify report: one line per claim the agent checked by running something (a test run, an API response, a migration count), with the raw output one click away, and a list of what it couldn't check and why. You read it top to bottom and pass, reject or waive each line.

## How your answer reaches the agent

Picks, comments, edits and verdicts are saved with the artifact, so the agent reads exactly what
you chose and where you pointed. How soon it reads them depends on the harness:

- **Claude Code, Codex and Antigravity** pick them up on their own. In Codex this starts once you
  trust Artideck's hooks in `/hooks`. The agent applies the comment, replies under it, and the
  page updates while you watch.
- **Cursor, Gemini CLI, OpenCode, Copilot CLI and the rest** read them when you ask, for example
  "read my comments on the settings board".

## The library

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/library-dark.webp">
  <img src="docs/images/library-light.webp" alt="The artifact library: a sidebar of projects, and for one project type filters, search and thumbnail cards for a slide deck, a whiteboard, an artboard, a document and an HTML bench">
</picture>

```bash
npx artideck
```

One local server lists every artifact in every project on the machine, with search and ⌘K to jump.
It doesn't need an agent session, and links keep working across restarts. `publish` turns one into
an [Artideck Cloud](https://artideck.dev) link when you want to share it.

To get a persistent `adeck` command without any harness plugin:

```bash
npx artideck install --mode artifacts --harness none
adeck
adeck /path/to/project
```

You need Node.js 20.12 or newer. The installer keeps its runtime outside the npx cache, creates
`~/.local/bin/adeck` (a command shim on Windows) and prints the PATH line for your shell.
`npm install -g artideck` also works and keeps npm as its update channel. `adeck update` updates
the CLI and the plugins it installed, `adeck doctor` checks the install, and `adeck uninstall`
removes what it added but keeps your artifacts. The [CLI guide](docs/artifacts-cli.md) has every
command.

To count installs, the installer and the first `adeck` start each send one anonymous ping to
Artideck Cloud: a random install id, the version and the harness you picked. Nothing about you, your
projects or your artifacts. `ARTIDECK_TELEMETRY=0` or `DO_NOT_TRACK=1` turns it off. When you sign
in to Artideck Cloud, the same install id goes with the sign-in and is tied to your account, whether
or not pings are on.

## Artifacts only, or the full workflow

The installer asks which one you want.

- **Artifacts only** (`--mode artifacts`): the nine formats and the comment loop. How your agent
  plans and writes code stays the same. Send `Show me three directions for a settings page` and
  an artboard opens.
- **Full workflow** (`--mode full`): the artifacts plus skills that take each task from idea to a
  verified change. Send `Let's make a react todo list` and the agent opens an artboard before it
  writes any code.

```mermaid
flowchart LR
  I[Idea] --> B[Brainstorm] --> A[Artifacts] --> S[Spec] --> T[Build] --> V[Verify] --> L[Land]
```

In the full workflow the agent decides how much process a task needs. Boards you pick on an
artboard are the design and get built in the same turn. It writes a spec only when the build needs
one, and it stops to wait for you only on what only you can answer. It builds with tests, keeps a
ledger of its judgment calls across context compaction, gets one fresh review of the branch, and
tells you how to land it. [How it works](docs/workflow.md)

You can switch later: `adeck install --mode full --harness codex,pi` (or `--mode artifacts`).

## Harnesses

The plugin runs its own launcher, which needs Node.js and npm in the agent's environment. On first
use it downloads `artideck` and caches each release under `~/.cache/ryugi/artifacts/`. It checks
for updates at most once a day and can reuse a cached release offline, so only the first run needs
network access.

### Claude Code settings

Claude Code has hosted Artifacts of its own. Artideck keeps yours as files in the repo instead
([Artideck vs Claude Artifacts](https://artideck.dev/vs/claude-artifacts),
[Artideck for Claude Code](https://artideck.dev/for/claude-code)). To turn the hosted ones off, add
this key at the top level of `~/.claude/settings.json` and leave your other settings as they are:

```json
{
  "disableArtifact": true
}
```

### Other harnesses

| Harness       | Command                                                                                               |
| ------------- | ----------------------------------------------------------------------------------------------------- |
| Antigravity   | `agy plugin install https://github.com/Innei/artideck`                                                   |
| Codex, Cursor | Add this repo as a local plugin source ([detail](docs/install.md#codex-cursor))                       |
| Devin CLI     | `devin plugins install Innei/artideck`                                                                   |
| Factory Droid | `droid plugin marketplace add https://github.com/Innei/artideck` then `droid plugin install adeck@artideck` |
| Gemini CLI    | `gemini extensions install https://github.com/Innei/artideck`                                            |
| Kimi Code     | `/plugins install https://github.com/Innei/artideck`                                                     |
| OpenCode      | [.opencode/INSTALL.md](.opencode/INSTALL.md)                                                          |
| Pi            | `pi install git:github.com/Innei/artideck`                                                               |
| OMP           | `npx artideck install --mode artifacts --harness omp`, or `omp plugin install https://github.com/Innei/artideck` (full workflow) |
| Qwen Code     | `qwen extensions install Innei/artideck`                                                                 |
| Hermes Agent  | `hermes plugins install Innei/artideck --enable`                                                         |
| Muse          | `muse plugins install ./` then `muse plugins approve adeck`                                           |
| DeepSeek Harness | `dsh plugin --profile <profile> add github:Innei/artideck#path:.dsh` ([detail](docs/README.dsh.md))       |
| ZCode            | `zcode plugins marketplace add /path/to/artideck` then `zcode plugins install adeck@ryugi-dev` ([detail](docs/README.zcode.md)) |

Updates and caveats for each one: [docs/install.md](docs/install.md).

## Installing with an AI agent

This section is for the agent doing the install.

1. **Ask which install they want and wait for the answer.** Don't choose for them, and don't
   assume the full workflow; many people want only the artifacts.
   - **Artifacts only** (`--mode artifacts`): artboards, documents, whiteboards, HTML benches,
     slides, reports, storyboards, tables and verify pages, with comments going back to the agent.
     The agent opens one when asked, or when a picture decides faster than text. How it plans and
     writes code stays the same.
   - **Full workflow** (`--mode full`): the artifacts, plus skills that take each task through
     brainstorm, spec, build and verify, with worktrees. They start on their own: "Let's make a
     react todo list" opens a brainstorm and an artboard before any code.

   If they are unsure, suggest Artifacts only; switching later is the same command with the other
   mode.

2. **Pick the harness**: the one you are running in, unless they name others. Targets:
   `claude-code`, `codex`, `cursor`, `gemini`, `opencode`, `pi`, `omp`, `copilot`, `agy`, comma-separated;
   `none` installs only the `adeck` command.
3. **Check Node.js 20.12 or newer** with `node --version`.
4. **Run the installer with explicit choices.** The wizard needs an interactive terminal, so pass
   both flags and `--yes`:

   ```bash
   npx artideck install --mode artifacts --harness claude-code --yes
   ```

5. **Check it** with `adeck doctor`. If `adeck` isn't on PATH yet, pass on the PATH instructions
   the installer printed.
6. **Tell them what is left**: start a new session of the harness. In Codex, trust Artideck's hooks
   in `/hooks`. In Claude Code, offer to add `"disableArtifact": true` to
   `~/.claude/settings.json` ([why](#claude-code-settings)); change that file only if they agree,
   and keep their other settings.

Devin, Droid, Kimi Code, Qwen Code, Hermes Agent, Muse, DeepSeek Harness and ZCode are not installer
targets. Their plugin commands in [Other harnesses](#other-harnesses) install the full workflow,
with no Artifacts-only option; say so and let them choose before you run one.

## Credits

Fork of [Superpowers](https://github.com/obra/superpowers) v7.0.0 by Jesse Vincent and [Prime Radiant](https://primeradiant.com) ([UPSTREAM.md](UPSTREAM.md)). [Issues](https://github.com/Innei/artideck/issues) and PRs welcome; [AGENTS.md](AGENTS.md) has the rules. Questions, setup help and early builds are in the [Discord](https://discord.gg/gfurvXWtx).

## License

Skills, harness integrations and docs: [Artideck License 1.1](LICENSE) — free to
use, modify and redistribute, with two exceptions. The Restricted Parties in
Schedule A (Tencent, Alibaba, ByteDance, Baidu, Huawei, Xiaomi, Meituan, JD,
PDD, NetEase, Kuaishou, Didi, Ant Group, iFlytek, SenseTime, and products such
as WorkBuddy, Qwen, Qoder and Trae) may use and modify the skills for their own
internal work, their employees included, but may not list them in a marketplace,
ship them in a product, or train models on them for others; and nobody may
scrape the skills into a marketplace. This is source-available, not an open
source license; material derived from Superpowers and contributions made before
2026-11-04 stay MIT (Exhibit B).

The artifacts application, published to npm as [`artideck`](https://www.npmjs.com/package/artideck), is proprietary (npm `license`: `UNLICENSED`) and not part of this repository. Releases up to 1.51.2 were published under AGPL-3.0-only.
