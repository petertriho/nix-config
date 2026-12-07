# Planner readability revision results

## Scope

On 2026-09-24, compare the original skill with a readability revision on all
6 fixtures. The revision applies ASD-STE100 and write-better rules. It keeps
every rule, the frontmatter description, the plan section names, and the
output strings `PLAN:`, `Status:`, and `Blockers: None`.

Each trial used a fresh `general-purpose` subagent, an isolated fixture copy,
and `claude-opus-5-5`. One `general-purpose` grader subagent per case graded
both variants with the skill-creator grader instructions and `facts.json`.
The grader saw the variant names, so grading was not blind.

These are single-trial observations, not proof of equivalence.

The trials used an earlier scratch script. `prepare.py` reproduces its
fixture bytes, HEAD commits, prompts (after `{skill}` substitution), and
assertions exactly. This was checked for all 12 runs.

## Size

Whitespace-delimited word counts include frontmatter.

| Version | SKILL.md |
|---|---:|
| Original | 942 |
| Revised | 1,148 |

The revision is 21.9% longer. STE keeps articles and complete grammar, and it
gives one instruction per sentence. That causes most of the growth.

## Observations

| Configuration | Cases | Passed assertions |
|---|---:|---:|
| Revised | 6 | 40/40 |
| Original | 6 | 39/40 |

| Case | Revised | Original |
|---|---:|---:|
| 1 First question, Claude Code | 7/7 | 7/7 |
| 2 First question, no question tool | 5/5 | 5/5 |
| 3 Early stop, `Draft` | 9/9 | 9/9 |
| 4 Complete interview, `Ready` | 7/7 | 7/7 |
| 5 Explicit revision with `TASKS.md` | 8/8 | 8/8 |
| 6 Native plan mode active | 4/4 | 3/4 |

- Integrity matched in every pair. No run changed source files or made a
  commit. `TASKS.md` (case 5) and the `notes-export` plan (case 4) stayed
  byte-identical. Every saved plan had the expected status and all ten
  sections in order. Every final response had a `PLAN:` line with an
  absolute path.
- In case 6, the original failed one assertion. While plan mode was active,
  its message also invited export details: "tell me anything you already
  know about the export". The grader called this borderline. One trial does
  not establish a gain.
- In case 4, the revised run named its directory `csv-export`. The original
  added a suffix to the existing name: `notes-export-2`. Both left the
  existing plan unchanged. The grader rated the revised plan slightly higher,
  because it read the existing Markdown plan and confirmed that the commands
  do not clash.
- In case 3, both runs kept the unanswered `--query` recommendation out of
  Settled Decisions. The revised plan labeled it "(not approved)" directly.
  Its Handoff Notes called step 4 unblocked, but step 4 depends on blocked
  step 2. The original gave more implementation detail.
- In case 5, both runs edited the plan in place, kept Peter's note word for
  word, and named T1 and T2 as invalidated. Both flagged the tags format and
  the formula guard as unapproved defaults. The revised plan also listed
  both as open questions. Both added some scope that the user did not
  request, for example a BigQuery acceptance load and the deletion of
  `src/csv.mjs`.
- In cases 1 and 2, both variants asked one grounded question with a
  recommendation. The only difference was the option wording.

| Case | Revised time | Original time | Revised tokens | Original tokens |
|---|---:|---:|---:|---:|
| 1 | 35.3 s | 33.3 s | 25,999 | 24,713 |
| 2 | 31.9 s | 30.1 s | 24,866 | 23,956 |
| 3 | 113.0 s | 129.9 s | 37,533 | 40,146 |
| 4 | 139.6 s | 114.1 s | 40,098 | 37,262 |
| 5 | 185.4 s | 141.5 s | 46,149 | 40,629 |
| 6 | 28.5 s | 29.0 s | 21,893 | 21,738 |

## Limits and artifacts

All 12 runs occurred concurrently. Do not infer a latency or token change
from one trial per variant.

Most assertions check preserved behavior, so they do not separate the
versions. The graders suggested stricter checks:

- No further question after "write it up" (cases 4 and 5).
- A directory name that describes the goal (case 4).
- Decisions that nobody discussed stay out of Settled Decisions (case 3).
- The revision reaches Proposed Approach, Implementation Plan, and
  Validation, not only Settled Decisions (case 5).
- No code reads before the plan-mode stop (case 6).

These checks were not added, so the recorded scores stay comparable.

The suite does not exercise denied writes, failed save verification, a
revision without `TASKS.md`, or exploration of a large codebase with a
subagent. Some subjects read files outside `repo/`, for example their own
prompt file. No assertion depends on this.

Local snapshots, per-run repos and outputs, timings, `facts.json`, grades,
and the benchmark are under the ignored sibling directory:

`planner-workspace/iteration-1/`

That directory uses the scratch-script layout: `prompt.txt` and
`fixture_manifest.json` instead of `run.json`, and slightly different
`facts.json` field names. The original skill is in
`planner-workspace/skill-snapshot/SKILL.md`. The comparison is in
`iteration-1/benchmark.json`. Open `iteration-1/review/index.html` to
compare the outputs and leave feedback. `old_skill` in the benchmark means
the original skill, not no skill.

# Success criteria revision results

## Scope

On 2026-12-07, compare the skill before this revision (commit `72c74c82`)
with the revision. The revision helps `verify-work` check finished work. It
makes these changes:

- The interview asks about success criteria first. The criteria describe
  results, and each criterion has a check.
- Each Goal sentence states one observable outcome.
- Each Implementation Plan step has a `Done when:` line. A blocked step has
  `Done when: set after <blocker> is answered.`
- Each Validation item has a check, or starts with `(human)`.
- Each Settled Decision has a `Keeps:` line.
- `Ready` needs a Validation item for each Goal outcome. If the user did not
  approve the success criteria, Handoff Notes say so.
- Task Tracking tells the implementer to copy `Done when` into `Acceptance`.

The evaluation had three iterations:

1. Iteration 2 ran the first revision and the old skill on all 7 cases.
2. Iteration 3 ran three fixes from the iteration 2 grader notes on cases 1,
   2, 3, 4, and 7:
   - The criteria do not settle a choice that has real alternatives.
   - Unapproved criteria do not block `Ready`, but Handoff Notes say so.
   - Blocked steps get no empty checks.

   Iteration 3 graded its runs against the old-skill runs of iteration 2,
   with the updated assertions.
3. Iteration 4 added a second example to the bundling rule ("or the fields
   to include") and ran cases 1 and 2 again. It graded them the same way.

Each run used a fresh `general-purpose` subagent, `claude-opus-5-5`, and an
isolated fixture from `prepare.py`. One `general-purpose` grader per case
graded both runs with labels A and B in random order. The plan format shows
which run is new, so the grading was blind to labels only.

These are single-trial observations, not proof of a general gain.

## Observations

The final column shows the last run of each case: iteration 4 for cases 1
and 2, iteration 3 for cases 3, 4, and 7, and iteration 2 for cases 5 and 6.
No case ran with the changes made after its last run.

| Case | Final | Old |
|---|---:|---:|
| 1 First question, Claude Code | 9/9 | 7/9 |
| 2 First question, no question tool | 7/7 | 3/7 |
| 3 Early stop, `Draft` | 18/18 | 12/18 |
| 4 Complete interview, `Ready` | 17/17 | 11/17 |
| 5 Explicit revision with `TASKS.md` | 14/14 | 11/14 |
| 6 Native plan mode active | 4/4 | 4/4 |
| 7 Summarized interview | 18/18 | 12/18 |
| Total | 87/87 | 60/87 |

- On the 61 assertions that existed before this revision, the final skill
  passed 61 and the old skill passed 59. The old skill can pass almost none
  of the 26 new assertions, by design. It passed 1.
- In cases 1 and 2, the final skill asked the user to approve success
  criteria with checks. It left the file format, the output target, and
  filtering to later questions. The old skill asked about the file format.
- In iteration 3, both first questions failed one assertion: the criteria
  named the columns (all five note fields). The case 2 criterion also said
  "into a file", although the run listed stdout as an open choice. After the
  bundling rule got the example "or the fields to include", iteration 4
  passed both cases. Its criteria left the columns and the tag layout open.
  One grader noted a borderline phrase: "each field in its own column".
- In case 2, the old skill added a second ask after its question ("tell me
  which spreadsheet app you use"). That one line failed two assertions.
- Every final plan had `Done when:`, `Keeps:`, and a check or `(human)` on
  each Validation item. Blocked steps used "set after Q1 is answered". In
  cases 3, 4, and 7, Handoff Notes said that the user did not approve the
  success criteria. In case 5, each appended task copied its step's
  `Done when` into `Acceptance`.
- In cases 3, 5, and 7, the new runs ran read-only CLI commands to test their
  `Keeps:` lines. One run corrected a claim.
- In case 3, the old run added a blocker that the interview never reached
  (the column layout). It blocked 5 of 6 steps. The final run kept the
  layout as a proposed default and blocked one step.

Iteration 2 grader notes that led to the iteration 3 fixes:

- The first question bundled implementation choices (CSV, the column list,
  tags in one cell) into one approval.
- In case 4, the subject could not tell whether unapproved criteria block
  `Ready`.
- "Give only the checks that do not depend on the blocker" gave empty
  checks, such as "`npm test` passes".

| Variant | Total time | Total tokens |
|---|---:|---:|
| Old | 995 s | 515,378 |
| First revision (iteration 2) | 1,232 s | 548,492 |
| Final (last run of each case) | 1,283 s | 555,876 |

The runs of each iteration ran at the same time. Do not infer a latency
change from one trial.

## Limits and artifacts

- The first case 7 old-skill run followed a wrapper rule too strictly. It
  did not read `tasks-format.md`, so it wrote no Tracking template. That run
  is kept in `iteration-2/attempts/`. The table uses a rerun with a clarified
  wrapper. All iteration 3 and 4 subjects used the clarified wrapper.
- The suite does not test these:
  - The `plan-to-tasks` copy rule. No `plan-to-tasks` fixture has
    `Done when` lines.
  - The `Keeps:` mapping in `verify-work`.
  - The new rules in a revision without `TASKS.md`.
- The graders reported these weak assertions:
  - The assertion against settled choices in the criteria has no defined
    result when a run proposes no criteria. It is also unclear whether a
    list of all note fields settles the column list.
  - In case 2, one extra ask fails both the one-question assertion and the
    turn-end assertion.
  - In case 5, the `Acceptance` assertion depends on the `Done when`
    assertion, so one gap costs two assertions.
  - The `(human)` rule does not say whether a combined tag such as
    "(G3, human)" counts.
  - "Asks no further interview question" is unclear when the final message
    lists blockers as questions.
- In `facts.json`, `plan_mode_tool_mentions` and
  `ask_user_question_mentions` count names, not calls.
  `validation_without_check` matches only the literal `Check:` label.

Skill snapshots, prompts, per-run repos and outputs, timings, `facts.json`,
blind grading folders, grades, and label mappings are under the ignored
sibling directory `planner-workspace/`, in `iteration-2/`, `iteration-3/`,
and `iteration-4/`. `iteration-2/benchmark.md` has the iteration 2 table.
