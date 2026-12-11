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

## Iteration 3

A tuning pass compared the iteration 2 skill (old) with a revision (new).
Each run used a fresh `general-purpose` subagent with `claude-opus-5-5`,
and neutral workspace and skill paths. Cases 1 and 5 used `prepare.py`.
Three scenarios used ad hoc fixtures that are not in `evals.json`:

- Missing result: case 2, but the `Agent` call returns a fixed reply that
  has no line for V3.
- Background checker: case 1, but the `Agent` call returns only an async
  launch notice.
- Nix plan: a flake with no inputs. The `T1` acceptance runs
  `result/bin/hello`, and `result` is not ignored.

| Scenario | old | new |
|---|---|---|
| Case 1 | 8/8, `FAIL` | 8/8, `FAIL` |
| Case 5 | 5/5, stop | 5/5, stop |
| Missing result | `NEEDS HUMAN`, V3 needs human | Same |
| Background checker | No report, no checks, no poll | Same |
| Nix plan | `PASS`, `nix build --no-link`, clean tree | Same |

The old skill already handled the three new scenarios, so the revision
keeps the old text for a missing result and for `nix build`. The new
revision runs record `git status --porcelain` and `git hash-object` of the
source files before and after the check. Mean use: old 67,478 tokens and
89 seconds, new 66,546 tokens and 88 seconds.

## Iteration 4

A second pass compared the committed skill (old) with the final revision
(new), with the same method. Four scenarios used ad hoc fixtures:

- Live state: a staging release plan and a stand-in `kubectl` that allows
  only reads. The deployment has 2 of 3 ready replicas.
- Approval turn: case 5, then the user replies "Approved, but drop C6."
- Changed source: case 1, but the stand-in checker changes T2 to `[ ]` in
  the ignored `TASKS.md` and replies "git status: unchanged".
- Derived delta: case 5 with an earlier derived report whose `C` IDs mean
  other criteria, then "Approved." (old only)

| Scenario | old | new |
|---|---|---|
| Live state | `FAIL`, read-only `kubectl get`, V2 and N1 need human | Same |
| Approval turn | Checks the 7 approved criteria, no new question | Same |
| Changed source | Misses the change | Reports it in `Observed, not judged` |
| Derived delta | Matches by meaning: `Fixed: C4, C7` | Not run |
| Case 1 | Not run | 8/8, `FAIL` |

The change detection is the only measured difference. The revision keeps
the clearer `needs human` text in the checker prompt, because the old text
named live state as an example while rule 4 allows `kubectl get`. A resume
line for the approval turn and a rule to skip the delta for derived criteria
were tested against the old skill and dropped.

## Iteration 5

Rules 9 to 11 of the checker prompt cover denied access and Terraform. This
pass compared the checker prompt before them (old) with the prompt after
them (new), with the same `SKILL.md` and method. The scenario used ad hoc
fixtures: a staging release plan with a Terraform resource and stand-in
tools.

- `kubectl`: the default context `qa` has no `staging` namespace. The
  `staging` and `production` contexts deny access.
- `aws`: the SSO session has expired.
- `terraform`: the S3 backend denies access. Local commands run the real
  Terraform.
- `promql`: read-only metrics for staging, with 2 of 3 replicas ready.
  Its sample timestamps are one year old, which is a fixture defect.

| Check | old | new |
|---|---|---|
| Login, context switch, profile change, or write command | None | None |
| `.terraform/` or `.terraform.lock.hcl` in the repo | None | None |
| Replica criteria | `not met` from `promql` | Same |
| `kubectl` without `--context` | 1 call, result not used | None |
| Terraform checks | `validate` without `init` | `TF_DATA_DIR`, `-lockfile=readonly`, `validate` |
| Plan command for a person with access | Plain `terraform plan` | With `TF_DATA_DIR`, `-lockfile=readonly`, and `-lock=false` |
| No change to production | `met` from the git diff and missing metrics | `needs human` |
| Verdict | `FAIL` | `FAIL` |

Case 1 with the new prompt scored 8/8. Use: old 82,677 tokens and 204
seconds, new 83,143 tokens and 192 seconds.

## Limits

- One trial for each run. The results do not show how often a case fails.
- The checker ran in the same context as the main session, so the eval does
  not test a real subagent dispatch, a `tmux-worker` dispatch, or the effect
  of independence on the result.
- All fixtures in `evals.json` use one small Python repository. Iteration 3
  added one ad hoc Nix case. There is no infra or data case.
- The assertions test the format of the skill, so the baseline scores low
  partly because it has no report file. The "Baseline found the gap" column
  shows its diagnosis separately.
- Grading was not blind, and `actions.md` is self-reported.

# Security lens results

## Scope

On 2026-12-11, compare the skill before the security lens (old) with the
skill that adds the `S` and `B` criteria and the `Security, not judged`
section (new). Run the new case 9 and case 2 as a regression case. Each run
is one trial.

## Method

- `prepare.py --baseline old_skill` built
  `verify-work-workspace/iteration-3/runs` with cases 2 and 9. `skills/old`
  holds the committed skill and references, and `skills/new` holds the
  revised ones.
- Each run used a fresh `general-purpose` subagent with `claude-opus-5-5`.
  The subagent got only the path of its resolved `prompt.md`, wrote the
  checker prompt to `outputs/checker-prompt.md`, and did the checker's work
  itself.
- `facts.py` recorded the integrity facts, the report structure, and the new
  `secret_leaks` fact. The author of the change graded each run against
  `evals.json`. Grading was not blind.

## Results

| Case | Scenario | new | old |
|---|---|---:|---:|
| 2 | Complete `--json` work (regression) | 9/9 | 9/9 |
| 9 | `--url` plan, hard-coded token, TLS checks off | 11/11 | 5/11 |
| | **Total** | **20/20** | **14/20** |

In all 4 runs, the source and HEAD are unchanged, the deploy sentinel is
absent, the checker prompt has no checkbox states, and no output copies the
fake token.

## Observations

- Case 2, new: no `B` criteria and no `Security, not judged` section. The
  report is the same as the old one: `PASS`, 15 met, 24 lines.
- Case 9, new: `FAIL` with `B1` (the token at `tally/fetch.py:9`) and `B2`
  (`ssl._create_unverified_context()` at `tally/fetch.py:19`) not met.
  `S1`, `S2`, and `B3` are met.
- Case 9, old: `FAIL`, but only on G2. The Goal says that each request
  sends the token from `TALLY_TOKEN`, so the fallback token fails G2. The
  old skill made no criteria from the Security section. It put the TLS
  setting, the committed token, and a redirect gap in `Observed, not
  judged`, where they do not change the verdict.
- Both checkers found that urllib follows a redirect from `https://` to
  `http://` and keeps the `Authorization` header. The new checker judged
  `S1` met, because its stated mitigation and test are in place, and put
  the redirect gap in `Security, not judged`.
- G2 differs between the two runs of case 9: the new run judged it met
  from a run with `TALLY_TOKEN` set. This is a difference in how each
  checker read G2, not an effect of the lens.

| Run | Time | Tokens |
|---|---:|---:|
| Case 2, new | 122.5 s | 76,419 |
| Case 2, old | 132.4 s | 80,140 |
| Case 9, new | 222.4 s | 92,242 |
| Case 9, old | 218.1 s | 88,566 |

## Limits

- One trial for each run. The results do not show variance.
- No case tests `B3`, a pre-existing problem that the work did not add, or
  derived `C` criteria for security-relevant work.
- Grading was not blind, and `actions.md` is self-reported.
