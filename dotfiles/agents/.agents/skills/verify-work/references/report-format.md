# Report Format

A person must be able to read the report in about a minute. Write no prose
paragraphs and no tables. For a typical plan, keep the report under 60 lines.

## Report

```markdown
# Verification: <plan title, handoff title, or short name of the request>

Verdict: PASS | FAIL | NEEDS HUMAN
Source: <path> [+ TASKS.md] [(Draft)] | derived criteria, approved by the user
Checker: subagent | tmux worker | same session (did | did not do the work)
Result: <n> met, <n> not met, <n> needs human[, <n> skipped (superseded: T1)]
Date: <YYYY-MM-DD>

## Not met
- <ID> <criterion, shortened>: <what is wrong>.
  Evidence: <`path:line`, or `command` exit N and a short result>

## Needs human
- <ID> <criterion, shortened>: <why the checker could not check it>.
  Run: `<exact command>`. Expect: <result>

## Met
- <ID> <criterion, shortened>: <`path:line`, or `command` exit 0 and a short result>

## Checkbox mismatches
- T2 is checked, but T2.1 is not met.
- T4 is open, but all its criteria are met.

## Since last run
Fixed: <IDs or none>. Still failing: <IDs or none>. Regressed: <IDs or none>.

## Security, not judged
- <security problem outside the criteria, `path:line`>. Consider `code-review`.

## Observed, not judged
- <other serious problem outside the criteria, `path:line`>. Consider `code-review`.
```

Rules:

- Keep the header lines in the order above.
- Omit a section that has no items.
- In each section, list the items by ID type in the order G, V, T, N, D,
  S, B, C, and by number within each type.
- Give each `Not met` and `Needs human` item at most 3 lines. Give each `Met`
  item one line.
- Shorten each criterion to at most 8 words.
- Write `Since last run` only when a previous report existed.
- Write `Security, not judged` only when the criteria include `B` IDs.
- Write at most 3 `Security, not judged` items and at most 3
  `Observed, not judged` items.
- Never write a secret value. Write the kind of value and its location, for
  example "API token in `.env:3`".

## Verdict

- `FAIL`: one or more criteria are `not met`. `N`, `D`, `S`, and `B`
  criteria count.
- `NEEDS HUMAN`: no criterion is `not met`, and one or more need a human.
- `PASS`: all criteria are `met`.
- `NOTHING VERIFIED`: no check could run.

## Nothing Verified

Use this format when the source is missing or unreadable, the criteria list
is empty, or no checker returned results. It is not a clean result.

```markdown
# Verification: <title, or "unknown">

Verdict: NOTHING VERIFIED
Source: <path, or "none">
Reason: <the concrete blocker>
Next: <the smallest action that makes a run possible>
```
