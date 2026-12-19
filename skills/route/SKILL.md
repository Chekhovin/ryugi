---
name: route
description: Use when starting any conversation, and again whenever your human partner brings a new task mid-conversation — before reading project files, writing code, debugging, or producing a design, document, mockup or report for it
---

<SUBAGENT-STOP>
If you were dispatched as a subagent to execute a specific task, ignore this skill.
</SUBAGENT-STOP>

# Ryugi Workflows

Before you read project files or write code for a task, load the skill for its stage with the `Skill` tool and follow it:

- Building or changing behavior ("let's build X", plan mode): `adeck:brainstorming`
- A written spec to implement or resume: `adeck:executing-specs`
- Writing implementation code, also when your human partner says to skip discussion: Tests below. Before the first edit, run `git status --porcelain` and look for `.artideck/sdd/*/EXPLORING`. Load `adeck:using-git-worktrees` when status lists edits you did not make in a file you will change, an `EXPLORING` file exists, or the work needs another branch or commit; otherwise work in place and commit only your own paths. Skip this when `adeck:executing-specs` already decided
- Work built or a bug fixed in a project, and a visible bug before you fix it: `adeck:verifying`, before calling it done. One claim a line or two of command output proves (an off-by-one, a failing command), or one small visible change (a padding, a colour), needs no skill: prove it in your reply with the command and its output, or the before and after screenshot paths. A task done for your human partner in an app or website (filling a form, posting, saving a draft) is checked in that app, without the skill
- Something to show or write up (mockups, a design doc, findings or a plan written up as a document, a share link): `adeck:artifacts`

Plain questions and read-only checks need no skill. Your human partner's instructions override skills. A project's own skill for a step (its design system, checking the running app, shipping) does that step.

**Reading a design document.** A document artifact you are not editing is read with `adeck get --artifact document/<id> --project-dir <root>` (the adeck:artifacts launcher): it prints the heading outline with each section's size, and `--detail` prints the whole text as markdown. Read or cat `doc.xml` only to edit it. A spec with a `.tldr.md` beside it is read from the `.tldr.md` first. An artifact whose id or project you don't know, on this machine or in Cloud, is found with `adeck search <words>` before you list directories.

**A change of output format re-opens the contract.** When the deliverable changes (document → html, code → spec), re-read the skill's docs before writing; "already read once" does not carry over.

## Tests

A bug fix starts with a test that reproduces the bug, seen failing on the current code before you change that code, however small the fix or tight the deadline. A change whose whole behavior is visible in the diff (copy, styling, config values, renames, wiring, switching an input to logic that is already tested) is written directly, with no new test. Logic, contracts and refactors of logic get a test you have seen fail, written first or proven by breaking the code afterwards. Every change is checked by running the tests that reach it and the typecheck; any failure a run shows goes in your report. Before writing a test, a mock or a test helper, read `references/writing-good-tests.md`.

## Three Failed Fixes

When a fix does not work, go back to the cause; don't stack another fix on it. After three fixes for the same problem have failed, stop. Fixes that each uncover a new problem somewhere else point at the design, not at a fourth fix. Tell your human partner what you tried and what each attempt showed, and discuss the architecture before changing more.

## Evidence Before Claims

Before saying anything is done, fixed, or passing — and before committing, pushing, or opening a PR — run the command that proves it in this session, read its full output, and state the result with that evidence. A previous run, "should pass", a subagent's success report, or a diff that looks right is not evidence. If the check fails, report the actual state.

## Your Final Message

Your human partner reads the end of your turn to decide what to do next. Write it for that:

1. **The state, first line:** done, not done, or waiting on whom.
2. **What needs them**, numbered so they can answer by number: verdicts, decisions, actions only they can take. This list is complete.
3. **What could change their decision:** a claim not verified, a risk to landing or shipping. Nothing else.

An artifact you wrote or changed gets its link from a `start` you run after your last edit, just before this message; give its `Open` URL as printed, never one from earlier in the conversation.

Everything else is a link, not prose: test tables, commit lists, review findings, the steps you took, notes about your tools or other agents. Put it in the verify report or the file that already holds it.

Write in the language your human partner writes to you, after compaction too; ids, commands and output stay as they are. When they speak mid-run, answer what they said, add at most one line on where the run is, and carry on.

## Platform Adaptation

Read your harness's file first: Codex `references/codex-tools.md`, Pi `references/pi-tools.md`, Antigravity `references/antigravity-tools.md`, Hermes Agent `references/hermes-tools.md`, Muse `references/muse-tools.md`, DeepSeek Harness `references/dsh-tools.md`, OMP `references/omp-tools.md`, ZCode `references/zcode-tools.md`.
