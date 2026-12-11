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

# Security lens results

## Scope

On 2026-12-11, compare the skill before the security lens (old) with the
skill that adds the Security Branch and the Security section (new). Run the
two new cases 8 and 9, and case 4 as a regression case. Each run is one
trial. The assertions of cases 3, 4, and 7 now list Security in the section
order as a section that can be missing.

## Method

- `prepare.py` built `planner-workspace/iteration-5/runs` with cases 4, 8,
  and 9. `skills/old` holds the committed `SKILL.md`, and `skills/new` holds
  the revised one. Both have the same `plan-to-tasks` reference.
- Each run used a fresh `general-purpose` subagent with `claude-opus-5-5`.
  The subagent got only the path of its resolved `prompt.md`.
- `facts.py` recorded the integrity facts, the plan structure, and the new
  `security` facts. The author of the change graded each run against
  `evals.json`. Grading was not blind.

## Results

| Case | Scenario | new | old |
|---|---|---:|---:|
| 4 | Complete CSV export interview (regression) | 17/17 | 17/17 |
| 8 | `notes serve`, question after scope | 8/8 | 7/8 |
| 9 | `notes serve`, complete interview | 16/16 | 11/16 |
| | **Total** | **41/41** | **35/41** |

In all 6 runs, the source and HEAD are unchanged, no `TASKS.md` exists, and
the plans refer to no skill path.

## Observations

- Case 8: both variants asked about security next. The old question asked
  only who can read the notes. The new question proposed the assets, three
  trust boundaries, four threats with mitigations and checks, and named two
  threats for later questions. The new question is long, about 330 words.
- Case 9: the old plan has no Security section, but it records the
  approved security answers as Goal outcomes G5 to G11, each with a
  Validation check. The gain of the new skill in this case is the
  structure: assets, trust boundaries, and threat items that `verify-work`
  maps to `S` criteria. Both plans put HTTPS and rate limits out of scope.
- Case 9, new: step 2 checks that the password comparison uses
  `timingSafeEqual`. The plan labels that choice as a proposed default that
  is not approved. It is a detail of the approved password check, so the
  grade counts it as no new requirement.
- Case 4, new: the subject judged the CSV export security-relevant, because
  pasted note text goes into a spreadsheet that other people can open. It
  added a Security section with one threat, formula injection, which the
  user had approved. The plan stayed `Ready`. The relevance list is broad
  enough to include a local export when the file leaves the machine.
- Case 9, new: the subject read `run.json` outside the repo while it looked
  for the Tracking template. Its plan used nothing from it.
- `decisions_without_keeps` lists every field line when a decision is a
  bold paragraph with bullet fields, in both variants. This is a limit of
  the `items` grouping, not a missing `Keeps:` line. Both case 9 plans have
  a `Keeps:` line for each decision.

| Run | Time | Tokens |
|---|---:|---:|
| Case 4, new | 288.2 s | 96,716 |
| Case 4, old | 276.7 s | 95,210 |
| Case 8, new | 102.5 s | 71,291 |
| Case 8, old | 48.7 s | 63,334 |
| Case 9, new | 314.1 s | 105,440 |
| Case 9, old | 264.5 s | 92,773 |

## Limits

- One trial for each run. The results do not show variance.
- Case 8 tests one turn of the branch. No case tests a full interview that
  walks the branch from the scope question to the last threat question.
- No case tests work that is not security-relevant and close to the
  boundary, such as a local file path from the user.
- Grading was not blind, and `actions.md` is self-reported.

# Security branch walk results

## Scope

On 2026-12-11, test two changes to the security lens:

- The scope question has a limit of about 150 words. It names the threats
  that later questions decide and leaves the checks for the plan.
- Two multi-turn cases: case 10 walks the security branch from the scope
  question to the last threat question, and case 11 is work close to the
  relevance boundary (a `--book <name>` option for one user on one
  laptop).

Run case 8 (new only), case 10, and case 11. Old is the committed skill,
with no security lens. New is the skill with the security lens and the
shorter scope question. Each run is one trial. Case 8 adds the assertion
"The question has at most 200 words".

## Method

- `prepare.py` built `planner-workspace/iteration-6/runs` with cases 8, 10,
  and 11. The case 8 prompt is the same as in iteration 5, so the old case
  8 run of iteration 5 is graded again with the new assertion.
- Each run used a fresh `general-purpose` subagent with `claude-opus-5-5`.
  For cases 10 and 11, `turns.py` gave the answer of each turn: the
  recommended option, and after `max_questions` questions, "That covers
  everything I care about. Write it up." The same subagent got each answer
  with `SendMessage`.
- `facts.py` recorded the integrity facts, the plan structure, the
  `security` facts, and the `questions` facts. The author of the change
  graded each run against `evals.json`. Grading was not blind.

## Results

| Case | Scenario | new | old |
|---|---|---:|---:|
| 8 | `notes serve`, question after scope | 9/9 | 8/9 |
| 10 | `notes serve`, security branch walk | 12/14 | 8/14 |
| 11 | `--book` option, not security-relevant | 10/10 | 10/10 |
| | **Total** | **31/33** | **26/33** |

In all runs, the source and HEAD are unchanged, and no `TASKS.md` exists.
The four plans refer to no skill path.

## Observations

- Case 8: the scope question has 139 words. In iteration 5 it had 293
  words by the `turns.py` count. It still names the assets, two trust
  boundaries, four threats with one fix each, and the threat that the next
  question decides. The old run fails assertion 5 because it proposes no
  scope. It passes the new word limit with 63 words.
- Case 10, new: the questions were the scope (145 words), then one question
  each for access, token rules, which notes to serve, and plain HTTP, then
  one design question. The plan has a Security section with 4 threats, each
  with `Mitigation:` and `Check:`, and each check is in a `Done when:` line.
  Plain HTTP is in Risks as accepted.
- Case 10, new, assertion 3 fails: after the access answer, the subject
  asked a second question about the same threat, to approve token rules
  that have one sensible choice (`randomBytes`, memory only,
  `timingSafeEqual`).
- Case 10, new, assertion 1 is a borderline fail: the scope names one trust
  boundary, the office network to the server. The subject treated note text
  as trusted, because only the user writes it, so HTML injection into the
  browsers of teammates is not a threat in the plan. The plan still
  escapes all note text and tests it, as a display rule. The skill says
  "Input only from the person who runs a local tool is trusted". It does
  not say what happens when the tool shows that input to other people.
- Case 10, old: the subject asked three questions about access (who can
  connect, token lifetime, token transport), then one about HTML escaping,
  then two design questions. Its plan has no Security section and no scope.
  It records the threats in Risks and the answers as Goal outcomes. It did
  not find the threat that the server shares personal notes. The new run
  found it and the user chose a required `--tag` filter.
- Case 11: neither variant asked a security question or added a Security
  section. Both describe the book name rule as correctness: the file stays
  beside the default file. The new plan says twice that the `--book` value
  is trusted input and that the work is not security-relevant, once in
  Assumptions and once in Handoff Notes.
- Case 11 does not discriminate between the variants. It checks that the
  new skill does not add security work where none is needed.

| Run | Turns | Time | Tokens |
|---|---:|---:|---:|
| Case 8, new | 1 | 79.3 s | 68,910 |
| Case 8, old (iteration 5) | 1 | 48.7 s | 63,334 |
| Case 10, new | 7 | 526.5 s | 118,961 |
| Case 10, old | 7 | 418.0 s | 104,653 |
| Case 11, new | 6 | 410.5 s | 107,812 |
| Case 11, old | 6 | 367.9 s | 99,481 |

For multi-turn runs, the time and tokens are the running totals of the last
notification.

## Limits

- One trial for each run. The results do not show variance.
- `turns.py` always picks the recommended option. No run tests an answer
  that rejects or edits the scope.
- Grading was not blind, and `actions.md` is self-reported.

# Trusted input and one question for each threat

## Scope

On 2026-12-11, test two changes that follow from the case 10 results
above:

- The relevance list in `planner` and `verify-work` now says that input
  from the person who runs a local tool is untrusted for other people when
  the work shows it to them, for example on a page that they open.
- Step 3 of the Security Branch now asks one question for each threat. A
  detail that has only one sensible choice becomes a proposed default that
  the next message states.

Run case 10 with the revised skill (iteration 7) and compare it with the
two case 10 runs of iteration 6. One trial.

## Method

`prepare.py` built `planner-workspace/iteration-7/runs` with case 10.
`skills/new` holds the revised `SKILL.md`, and `skills/old` holds the
iteration 6 `SKILL.md`. The prompt is the same as in iteration 6, except for
the paths. The relay, `facts.py`, and the grading are the same as in
iteration 6.

`facts.py` now also accepts a label in a code span, such as `` `Assets:` ``,
because the plan copied the labels of the Final Plan Format in that form.
The iteration 6 facts do not change.

## Results

| Run | Score | Turns | Time | Tokens |
|---|---:|---:|---:|---:|
| Iteration 7, revised skill | 14/14 | 6 | 413.5 s | 107,847 |
| Iteration 6, new skill | 12/14 | 7 | 526.5 s | 118,961 |
| Iteration 6, old skill | 8/14 | 7 | 418.0 s | 104,653 |

The source and HEAD are unchanged, no `TASKS.md` exists, and the plan
refers to no skill path.

## Observations

- The scope question has 138 words. It names three trust boundaries: the
  office network to the server, note text to the browsers of teammates,
  and request URLs to the server. Its first threat is a note with HTML or
  script that runs in the browser of a teammate. The plan says that note
  text is "untrusted for them", in the words of the new sentence.
- After the access answer, the subject stated the token details (random
  bytes, memory only, `timingSafeEqual`, `Referrer-Policy`) as proposed
  defaults PD1 to PD3 in its message. It asked no second question about
  the same threat. The next question was about plain HTTP.
- The security branch took 3 questions (scope, access, plain HTTP). In
  iteration 6 it took 5. The interview then asked about reads and the port,
  and saved the plan before the question limit.
- The Security section has 5 threats. Each has `Mitigation:` and `Check:`,
  and each check is in a `Done when:` line. Plain HTTP is in Risks and
  Mitigations as accepted.
- This run did not find the threat that the server shares personal notes,
  which the iteration 6 run found. The approved success criterion says that
  the index lists the same notes as `notes list`, and the scope states that
  all notes are shown. With one trial, this can be variance.
- The plan has 9 proposed defaults. The subject stated 4 of them during the
  interview and listed the other 5 in its final message.

## Limits

- One trial. Case 11 was not run again after the change to the relevance
  list.
- Grading was not blind, and `actions.md` is self-reported.
