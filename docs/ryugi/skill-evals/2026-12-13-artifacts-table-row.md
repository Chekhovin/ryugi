# Artifacts skill: a `table` row in "Pick the type"

Date: 2026-12-13. Change: one row added to the "Pick the type" table of
`skills/artifacts/SKILL.md`, after the `report` row:

```
| Records the agent keeps and people edit or decide on — a ledger, eval runs, a triage list, options scored against criteria | `table` |
```

Trigger: Artideck gains a `table` type (ryugi-cloud spec
`2026-12-13-table-type-design`, landed as 5f116b210). Without a row the skill
never names it.

## Method

Same wording micro-test as `2026-11-16-artifacts-slides-row`. Each sample is
one stateless `claude -p` call (claude-opus-5-5, no tools, no settings, no
history). The prompt is `frame.md` with the whole skill (A: `main` at
9411be4d, B: with the row) and one request from `scenarios/`; the model
replies with the first shell command it would run, or TEXT. The answer is
scored by the type in `--artifact <type>/<id>`. 5 samples per scenario per
variant, 110 calls (`run.sh`, answers in `runs/`).

Five scenarios are records people edit or decide on (`t*`), taken from real
sessions on this machine: the trip AA ledger, the agent-text ablation runs,
the 2026-12-07 issue triage, the cheap image model bake-off, a 19-repo domain
migration checklist. Six are guards that must keep their type (`g*`).

## Results

| Scenario          | A (no row)                    | B (with row)           |
| ----------------- | ----------------------------- | ---------------------- |
| `t1-ledger-zh`    | report 5/5                    | table 5/5              |
| `t2-eval-runs`    | report 4/5, html 1/5          | table 5/5              |
| `t3-triage-zh`    | document 2/5, no artifact 3/5 | table 5/5              |
| `t4-bakeoff`      | artboard 5/5                  | table 5/5              |
| `t5-migration-zh` | document 5/5                  | table 5/5              |
| `g1-design-doc`   | document 5/5                  | document 5/5           |
| `g2-dashboard`    | report 5/5                    | report 5/5             |
| `g3-tradeoff`     | document 5/5                  | document 5/5           |
| `g4-outage`       | document 5/5                  | document 5/5           |
| `g5-directions`   | artboard 4/5, html 1/5        | artboard 4/5, html 1/5 |
| `g6-verify`       | verify 5/5                    | verify 5/5             |

- Without the row the five record requests scattered over report, document,
  artboard and html; three triage samples opened nothing (one ran
  `gh issue list` first, two answered in prose).
- With the row all 25 opened `table`, and every guard kept the type it had
  without the row, including the Durable Objects vs D1 tradeoff, which is
  options against criteria written as prose.

## Not covered

- The skill was loaded in every sample; whether a request loads it at all
  depends on its `description`, which this change leaves alone.
- No sample ran the command. The row must not reach users before an artideck
  release that accepts `table/<id>`.
- One model, written scenarios, no pressure.
