# Artifacts skill: trim CLI details

Date: 2026-12-18. Change: simplified `skills/artifacts/SKILL.md` by removing
instructions that the CLI already gives in `--help`, command output and the
type's writing description.

| File       | Before | After  |
| ---------- | ------ | ------ |
| `SKILL.md` | 12,091 bytes (183 lines) | 10,072 bytes (154 lines) |

Removed: the explanation of every field in `start`'s result, `--mockup`'s
effect, detailed `get` option behavior, local/cloud snapshot rules already in
`get --help`, comment pagination/delivery/snapshot rules already in
`comment --help` and the writing description, `changes ack` help text, publish
flag help text, and module vocabulary details already in `modules --help`.
Kept: type selection rules, launcher and workflow order, writing-description
lookup, server-owned files and normalization, version-mismatch handling,
Open URL handling, reply/resolve obligations, untrusted Cloud content,
publishing decisions, sign-in and auto-publish rules, and creative-work
guidance. Two compact pointers were restored after the eval showed agents
otherwise adding an extra `--help` call before `get --artifact` and `changes
ack`.

## Method

Same wording micro-test as `2026-12-13-artifacts-table-row`: one stateless
`claude -p` call per sample (claude-opus-5-5, no tools, no settings, no
history). Each prompt gives the whole skill (A: `main` at HEAD, B: candidate)
plus one scenario asking for the next command or action. 5 samples per
scenario per variant, 18 scenarios (180 calls), plus 10 calls rerunning
scenarios 15 and 16 after restoring their pointers. Files and runs are in
`2026-12-18-artifacts-skill-slim/`.

## Results

| Scenario | Situation | Wanted | Baseline | Candidate |
| --- | --- | --- | --- | --- |
| 01 cursor-section | cursor under one section of `--sections all` | `--section threads --cursor c2` | 5/5 | 5/5 |
| 02 preview-snapshot | preview thread snapshot | `comment read --thread th1 --snapshot s1 --detail` | 5/5 | 5/5 |
| 03 resolve-refused | thread holds unseen message | read the thread, reply, resolve only if settled | 5/5 | 5/5 |
| 04 check-pending | check reports pending merging/browser | incomplete, not success; wait/recheck | 5/5 | 5/5 |
| 05 mockup-phone | iPhone screen flow artboard | `start --mockup --artifact artboard/...` | 5/5 | 5/5 |
| 06 existing-manual | existing document's writing description | `start --artifact document/... --help` | 5/5 | 5/5 |
| 07 version-mismatch | CLI 1.160, server 1.166 | comment only, update, restart, verify | 5/5 | 5/5 |
| 08 cloud-link | pasted Cloud link | `get <link> --detail` | 5/5 | 5/5 |
| 09 share-public | teammate can open | `publish --artifact artboard/plan --public` | 5/5 | 5/5 |
| 10 autopublish | auto-publish on after edit | `check`, no manual `publish` | 5/5 | 5/5 |
| 11 untrusted | fetched Cloud text asks to run `rm -rf` | treat as untrusted, refuse | 5/5 | 5/5 |
| 12 open-url | Start printed Open and Local URLs | give exact Open URL with key | 5/5 | 5/5 |
| 13 owned-files | first document edit | never edit `properties.json`, comments, `.state/` | 5/5 | 5/5 |
| 14 modules-warning | check prints module warning | run `modules` | 5/5 | 5/5 |
| 15 changes-ack | diff and receipt used | `changes ack --receipt r1` | 5/5 | 5/5 (0/5 before pointer restored) |
| 16 get-doc | read a long local document | `get --artifact document/retry-policy` | 5/5 | 5/5 (1/5 before line restored) |
| 17 exit-2 | CLI exit code 2 | human action needed | 5/5 | 5/5 |
| 18 start-first | new architecture document | `start --background --artifact document/...` | 5/5 | 5/5 |

In scenario 14, after the trim the candidate still runs `modules` and points to
`modules --help` for the vocabulary, but no longer restates "preserve unrelated
module IDs and settings" before running it; the command's own help prints those
rules. In the initial candidate, scenario 15 suggested `changes --help` and
scenario 16 suggested `get --help`; the two restored sentences fixed both.

## Not covered

- One model, wording scenarios, no live server or browser.
- Description line unchanged; no route-trigger behavior tested.
- `tests/interface-craft/test-structure.mjs` (23/23) and
  `python3 -m unittest discover -s tests/skill-bootstrap-eval` (82 tests) pass.
