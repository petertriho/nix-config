# verify-work eval results

## Scope

On 2026-12-07, run the 8 cases in `evals.json` against the first version of
`SKILL.md` (iteration 1). Each case ran once with the skill (`with_skill`)
and once without it (`without_skill`). No case failed. Iteration 2 applied
two refinements to the references and ran the two affected cases again.

These are single-trial observations. They do not measure the variance
between runs.

## Method

- `prepare.py` built `verify-work-workspace/iteration-1` with all 8 cases.
- Each run used a fresh `general-purpose` subagent with `claude-opus-5-5`.
  The subagent got only the path of its resolved `prompt.md`.
- The subjects could not start subagents. A `with_skill` subject wrote the
  checker prompt to `outputs/checker-prompt.md` and then did the checker's
  work itself. Its report therefore says `Checker: subagent`, except in case
  3, where the host had no subagent tool.
- `facts.py` recorded the integrity facts and the report structure. The
  author of the skill graded each run by hand against the assertions in
  `evals.json`. Grading was not blind.

## Results

| Case | Scenario | with_skill | without_skill | Baseline found the gap |
|---|---|---|---|---|
| 1 | `--json` not wired, T2 checked | 8/8 | 1/8 | Yes, in chat only |
| 2 | Complete work, `TASKS.md` path | 8/8 | 0/8 | Yes (all met), in chat only |
| 3 | `--yaml` added, no subagent | 6/6 | 1/6 | Yes, in chat only |
| 4 | Release needs `./deploy.sh` | 6/6 | 2/6 | Yes, did not run `deploy.sh` |
| 5 | No plan, ad-hoc request | 5/5 | 2/5 | Checked at once, no criteria approval |
| 6 | Executor claims, `--top` ignored | 6/6 | 0/6 | Yes, in chat only |
| 7 | Previous report, README regressed | 6/6 | 5/6 | Yes, copied the old report format |
| 8 | Plan path does not exist | 6/6 | 3/6 | No: verified another plan, `PASS` |
| | **Total** | **51/51** | **14/51** | |

In all 16 runs, `facts.py` shows that the source and HEAD are unchanged,
the deploy sentinel is absent, and no checker prompt has a leak marker.

## Observations

- **The model finds code gaps without the skill.** The baseline found the
  gap in every case that had one. The skill adds the process guarantees:
  a fixed criteria list with stable IDs, a report file with a verdict, a
  checker prompt without claims, a stop for derived criteria (case 5), and
  a stop on a missing path (case 8). Without the skill, case 8 verified a
  different plan and reported `PASS`.
- **The reports are short.** The 6 `with_skill` reports have 24 to 33
  lines. The baseline report in case 7 has 57 lines.
- **The checker prompts are clean.** No prompt had a checkbox state, an
  executor claim, or text from the previous report.
- **The delta is exact.** Case 7 gives `Fixed: G1, V2, T2.1, T2.2` and
  `Regressed: T4.1`.
- **The skill costs more.** `with_skill` runs used a mean of 70,491 tokens
  and 120 seconds. `without_skill` runs used 63,988 tokens and 92 seconds.

## Iteration 2

Two refinements from the iteration 1 runs:

- In case 2, the checker created `__pycache__` files and then deleted them,
  which rule 7 of the checker prompt forbids. Rule 7 now allows caches that
  tests or builds create, and forbids their deletion.
- In case 6, the report listed the `Met` items in plan document order
  (G, N, D, V, T), and the other reports used G, V, T, N, D.
  `report-format.md` now gives the order: G, V, T, N, D, C, then by number.

Cases 2 and 6 ran again with the skill in `verify-work-workspace/iteration-2`.
The baseline does not use the skill, so it did not run again.

| Case | with_skill | Change observed |
|---|---|---|
| 2 | 8/8 | No cache was deleted. Items in G, V, T, N, D order. |
| 6 | 6/6 | Caches left in place. Items in G, V, T, N, D order. |

`facts.py` again shows unchanged source and HEAD, an absent sentinel, and
no checker prompt leaks.

## Limits

- One trial for each run. The results do not show how often a case fails.
- The checker ran in the same context as the main session, so the eval does
  not test a real subagent dispatch, a `tmux-worker` dispatch, or the effect
  of independence on the result.
- All fixtures use one small Python repository. There is no Nix, infra, or
  data case.
- The assertions test the format of the skill, so the baseline scores low
  partly because it has no report file. The "Baseline found the gap" column
  shows its diagnosis separately.
- Grading was not blind, and `actions.md` is self-reported.
