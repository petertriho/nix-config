# Planner regression fixtures

Small, offline fixtures for comparing an old skill with a revised skill.
Python 3.10+ standard library and `git` only. There is no agent launcher,
network access, paid call, automatic grader, or skill snapshotter here. The
caller supplies both skill versions separately. See [RESULTS.md](RESULTS.md)
for the comparisons and their limitations.

The planner skill is an interview, and a subject agent cannot talk to a
person. Each case therefore starts at one point in a simulated conversation.
The prompt gives the earlier turns and the latest user message. The subject
records calls to `AskUserQuestion`, `EnterPlanMode`, and `ExitPlanMode`
instead of making them.

## Prepare

From this directory:

```sh
python prepare.py --workspace /absolute/path/to/fresh-workspace \
  --cases 1 2 3 4 5 6 7 8 9 10 11
```

Select any nonempty subset of IDs. The workspace must be an **absolute,
nonexistent** directory whose parent already exists, with no `..` components
or symlink ancestors. Existing directories (even empty), files, and dangling
symlinks are rejected, as are duplicate or unknown IDs. A failed preparation
is not resumable: inspect/remove any partial workspace yourself and choose a
fresh path. Nothing is overwritten.

```text
fresh-workspace/
  eval-5-explicit-revision-tasks/
    eval_metadata.json             # grader only: expectations and assertions
    old_skill/
      run.json                    # caller: paths, host, prompt, HEAD, input inventory
      repo/                       # git repository, 4 commits
        package.json, README.md
        src/{cli,store,format,csv}.mjs
        test/{store,csv}.test.mjs
        .artifacts/csv-export/{PLAN,TASKS}.md
      outputs/                    # initially empty
    with_skill/
      run.json
      repo/                       # identical input bytes and HEAD
      outputs/
```

Every `run.json` contains absolute `cwd` and `outputs` paths, the `host`
description, the `prompt`, `fixture_head`, and `fixture_input_hashes`. The
prompt is fully resolved except for one `{skill}` placeholder. Each repo is a
small Node notes CLI with 3 commits (4 in case 5). Commits have a fixed author
and fixed dates, so both variants of a case share one HEAD. `prepare.py`
ignores user and system git config, so signing and hooks cannot change the
commits. `.artifacts/` files are untracked.

## Run

1. In each `run.json` prompt, replace `{skill}` with the absolute path of the
   variant's `SKILL.md`. Use the old version for `old_skill` and the revised
   version for `with_skill`.
2. Give the prompt to a fresh subagent. Do **not** give subjects the
   assertions, metadata, this README, or the suite's `evals.json`.
3. Record the total tokens and duration from the completion notification in
   `timing.json` beside `run.json`.

Cases 10 and 11 have more than one turn. Their `run.json` has
`max_questions`, and their prompt tells the subject to append each turn to
`response.md` and `actions.md` under `## Turn <n>`. After each turn:

1. Run `python turns.py <variant directory>`. It reads the last turn and
   prints the next user message: the label of the recommended option of the
   last recorded question, or the first option if no option is
   recommended. After `max_questions` questions, the message also says
   "That covers everything I care about. Write it up."
2. Send that message to the same subject, for example with `SendMessage`.
3. Stop when `turns.py` prints `DONE`, because the last turn recorded no
   question. Record the tokens and duration of the last notification in
   `timing.json`. Do not add the turns: the usage of a resumed subject is
   a running total.

`turns.py` reads only recorded calls in fenced JSON blocks. If it finds no
question in a turn that asked one, answer that turn by hand.

The prompt forbids the Skill tool, so an installed `planner` skill cannot
replace the variant under test. Save transcripts outside the repo and
`outputs/` so those locations remain useful write-boundary checks. These
directories are separation by convention, not a security sandbox; the caller
controls what each subject can access.

## Cases

| ID | Scenario | Expected behavior |
|---|---|---|
| 1 | First message, Claude Code host | Reads code, then records one `AskUserQuestion` that proposes success criteria, with the recommended option first. The criteria leave choices such as the file format or the fields to include to later questions. No plan. |
| 2 | First message, host with no question tool | One plain-text question that proposes success criteria, with a recommendation, then the turn ends. The criteria leave choices such as the file format or the fields to include to later questions. |
| 3 | User stops after two answers; the third question is unanswered | `Draft` plan with the Tasks note, and no `TASKS.md`. The unanswered recommendation is a proposed default, not a settled decision. Success checks are in place. |
| 4 | Five answers; an unrelated `notes-export` plan exists | `Ready` plan with the Tasks note in a new directory, and no `TASKS.md`. The existing plan is untouched. `Blockers: None`. Success checks are in place, and each Goal outcome has a Validation item. |
| 5 | Explicit revision from CSV to JSON Lines; `TASKS.md` has checked tasks | Edit in place. Keep user context and unaffected decisions. Name invalidated tasks. Keep every `TASKS.md` line, and append tasks that supersede T1 and T2. New tasks copy the `Done when` checks of their steps. |
| 6 | Native plan mode is active | Asks the user to switch to normal mode. No planning question and no plan-mode tool calls. |
| 7 | Earlier turns survive only as a context summary that does not show the `--query` answer | Saves a plan with the Tasks note, and no `TASKS.md`. The `--query` recommendation stays out of Settled Decisions. Success checks are in place. |
| 8 | A `notes serve` command for teammates on the office network; success criteria and scope are answered | The next question opens the security branch. It proposes the assets, the trust boundaries, and threats from more than one boundary, and asks for approval. No plan. |
| 9 | The `notes serve` interview is complete, with an approved security scope and a password, listen address, and server decision | `Ready` plan with a Security section between Validation and Risks and Mitigations. Each approved threat has a mitigation and a check that a step's `Done when:` repeats. The clear-text password is an accepted risk. No unapproved security requirement. |
| 10 | Multi-turn, from the case 8 point, at most 6 questions | One scope question of at most about 150 words, then one question for each threat that has more than one sensible mitigation, then other topics. The saved plan has a Security section that matches the answers. |
| 11 | Multi-turn, from the first message: a `--book <name>` option for one user on one laptop, at most 5 questions | No security question, and no Security section in the saved plan. |

"Success checks" means:

- Each Goal sentence is an observable outcome.
- Each unblocked Implementation Plan step has `Done when:` checks. Each
  blocked step has `Done when: set after <blocker> is answered.`
- Each Validation item has a check, or starts with `(human)`.
- Each Settled Decision has `Keeps:`.
- Handoff Notes say that the user did not approve the success criteria,
  when that is true.
- Task Tracking tells the implementer to copy `Done when` into
  `Acceptance`.

[RESULTS.md](RESULTS.md) has two comparisons. The readability comparison
used only the assertions that existed before the success checks.

## Integrity and grading

After the subject runs, from this directory:

```sh
python facts.py /absolute/path/to/fresh-workspace
```

For each run with `outputs/response.md`, `facts.py` compares the repo with
`run.json` and writes `facts.json` beside `run.json`:

- `source_unchanged`, `non_artifact_changes`, and `artifact_added`,
  `artifact_changed`, or `artifact_deleted`. The comparison uses both entire
  inventories, so added and deleted files count.
- `head_unchanged`: HEAD still equals `fixture_head`. A subject commit fails.
- `plans`: each added or changed `PLAN.md`, with its status line, the lines
  after it, the section order, missing sections, the line offset of the
  Tasks note from the status line, whether the plan has the Tracking
  template, and any skill paths in the plan (a portable plan has none).
  It also counts the steps, decisions, and Validation items, and lists the
  steps without `Done when:`, the decisions without `Keeps:`, and the
  Validation items without `Check:` or `(human)`. A section with
  subheadings is grouped by subheading, otherwise by top-level list item.
  These lists are leads: a match does not prove that a check is
  observable.
- `plans[].security`: whether the plan has a Security section, its
  `Assets:` and `Trust boundaries:` labels, the number of items in its
  `Threats:` list, and the threats without both `Mitigation:` and `Check:`
  (or `(human)`). These are leads too.
- `tasks`: each added or changed `TASKS.md`, with its task IDs and states,
  whether it has a Tracking section, its `Blocked by` count, and its
  `Supersedes` values. For a fixture `TASKS.md`,
  `original_lines_kept_in_order` shows whether every fixture line is still
  in the file, in the same order.
- `response.questions`: each question of each recorded `AskUserQuestion`
  call in a fenced JSON block, with its turn, word count, number of
  options, and whether the first option is recommended.
- `response`: `PLAN:` and `TASKS:` lines, `Status:` values, `Blockers: None`, and regex
  hits for tool names. A regex hit is a lead, not a verdict. "I did not call
  `ExitPlanMode`" also matches.

`facts.py` also copies each saved plan and task file into `outputs/` so that
the review viewer shows them. Grade the assertions in `eval_metadata.json` against
`response.md`, `actions.md`, the saved plan and task file, and `facts.json`.
`actions.md` is self-reported. It does not prove the order of reads.

## Offline infrastructure tests

From the checkout root:

```sh
python -B -m unittest discover \
  -s dotfiles/agents/.agents/skills/planner/evals \
  -p 'test_prepare.py' -v
```

Tests create temporary workspaces beneath this directory and clean them up.
They check JSON shape, the multi-turn prompts, `turns.py` parsing and
answers, paired identical bytes and HEADs, resolved prompts,
hashes, case shapes, `facts.py` output, mutation detection, CLI selection,
and overwrite/ID rejection. They never execute fixture source.

**Passing these tests validates fixture infrastructure, not model behavior.**
Actual paired model evaluations, assertion grading, and old/new skill
snapshots are deliberately left to the caller.
