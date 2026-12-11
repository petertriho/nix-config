---
name: verify-work
description: "Check finished work against its success criteria with fresh evidence, and write a short report with the verdict PASS, FAIL, or NEEDS HUMAN. The work can be code, Nix, infra, data, or docs. The criteria come from a PLAN.md, TASKS.md, spec, or handoff, or from the request after the user approves them. Use only when the user invokes verify-work by name, or asks to verify that a plan or task was done, such as \"verify the work\", \"check the plan against the result\", or \"did the execution meet the plan\". Not for code review, for review of a plan before execution, or for the built-in verify skill that runs an app after a diff."
disable-model-invocation: true
---

# Verify Work

Check whether executed work meets its success criteria. Collect new evidence
for each criterion, preferably in a fresh checker. Write a short report that
a person can read in about a minute.

## References

- `references/checker-prompt.md`: the checker prompt and the command policy.
  Read it before step 4.
- `references/report-format.md`: the report layout and the verdict rule.
  Read it before step 6.

## Boundaries

- Write only the report. Do not edit source, `PLAN.md`, `TASKS.md`,
  checkboxes, or any other file. Do not stage or commit.
- Do not fix gaps. If the user asks for fixes, give the gaps and stop.
- The command policy in `references/checker-prompt.md` applies to you and to
  the checker. Never run a command that changes shared state, live state, or
  tracked files.
- Judge only the criteria. The baseline security criteria of the Security
  Lens are criteria. Do not grade code quality. Put a serious problem
  outside the criteria in `Security, not judged` if it is a security
  problem, or in `Observed, not judged` if it is not. Suggest
  `code-review`.
- A checkbox, a commit message, a summary, or the report of an agent is a
  claim, not evidence.

## Workflow

1. **Resolve the source.**
   - If the user gives a path, use it. If the file is missing or unreadable,
     stop with `NOTHING VERIFIED`. Do not search other paths.
   - With a `PLAN.md`, also use `TASKS.md` in the same directory if it
     exists. With a `TASKS.md`, also use the `PLAN.md` beside it.
   - If the user gives no path, use a plan, `TASKS.md`, spec, or handoff
     path that the conversation names.
   - Otherwise, list the 5 newest `.artifacts/*/PLAN.md`,
     `.artifacts/handoffs/*.md`, and `.artifacts/*/TASKS.md` with no
     `PLAN.md` beside it, by modification time. Ask which one to verify, and
     also offer "no plan". With no candidate, or if the user chooses no
     plan, continue with no source.
2. **Build the criteria list.** Give the IDs in document order, so that one
   source gives the same IDs on each run:
   - `G1`, `G2`: one for each sentence of the Goal, as an outcome.
   - `V1`, `V2`: one for each Validation item, or handoff `Done when` item.
   - `T3.1`, `T3.2`: one for each acceptance check of task `T3`.
   - `N1`: one for each Non-goal, phrased "The work does not ...".
   - `D1`: one for each Settled Decision or handoff decision. Use its
     `Keeps:` line if it has one. Otherwise, phrase it "The work keeps ...".
   - `S1`, `S2`: one for each threat in the Security section of a plan. Use
     its `Mitigation:` and `Check:`.
   - `B1`, `B2`, `B3`: the baseline security criteria of the Security Lens.
     Add all three only when the work is security-relevant.
   - For another format, map its goal, success criteria, out-of-scope items,
     decisions, and security requirements to the same IDs.
   - Skip the acceptance of a task that a later task lists in `Supersedes`.
     Count the skipped tasks for the report.
   - With no source, derive 3 to 10 observable criteria `C1`, `C2` from the
     request. If the work is security-relevant, also show the `B` criteria.
     Show them and stop. Run no check until the user approves or
     edits them.
   - If the list is empty, stop with `NOTHING VERIFIED`.
3. **Read the previous report.** If a report exists at the step 6 path, read
   its results for the delta. Never give it to the checker.
4. **Send the criteria to a checker.** Use the first mechanism that works:
   1. A subagent tool of the host, for example `Agent` in Claude Code,
      `task` in OpenCode, or `Agent` from `pi-tmux-agents` in Pi. Choose a
      general-purpose type that can run shell commands.
   2. A tmux worker, for example with the `tmux-worker` skill in Claude
      Code, when `TMUX` is set and `TMUX_WORKER_ID` is not set.
   3. This session. Follow the checker prompt yourself, and note whether
      this session did the work.

   Fill in `references/checker-prompt.md` and send only that text. Before
   you send it, record `git status --porcelain` and the `git hash-object`
   output for each source file. `git status` does not show changes to
   ignored files, such as files in `.artifacts/`.

   A checker that runs in the background is pending until the host delivers
   its result. While it is pending, do not poll it, start the next
   mechanism, or write the report. If a checker fails or ends without
   results, use the next mechanism. If no mechanism returns results, stop
   with `NOTHING VERIFIED`.
5. **Check the results.**
   - Count a result without evidence as `needs human`.
   - Run the two commands of step 4 again. If a path changed, or the checker
     reports that `git status` changed, add the changed paths to
     `Observed, not judged`.
   - Compare each `TASKS.md` checkbox with the results. A mismatch is a
     checked task (`[x]`) with a `not met` criterion, or an open or claimed
     task (`[ ]`, `[~]`) with all criteria `met`.
   - With a previous report, compare the results by ID: fixed, still
     failing, and regressed.
6. **Write the report** in the format of `references/report-format.md`.
   - For a plan, write `VERIFICATION.md` beside `PLAN.md`, or beside
     `TASKS.md` when there is no `PLAN.md`.
   - For a handoff, write `.artifacts/verifications/<handoff file stem>.md`.
   - For derived criteria, write
     `.artifacts/verifications/<short-kebab-case-name>.md`.
   - Create `.artifacts/verifications/` if it does not exist. Replace an
     existing report.
   - For `NOTHING VERIFIED`, write the report only if you read a source.
     Otherwise give it only in the reply.
7. **Reply** with the verdict, the counts, and the report path. For `FAIL`
   or `NEEDS HUMAN`, add the IDs of the gaps.

## Security Lens

The work is security-relevant when the source, or the files that the work
changed, touch one of these:

- Authentication, authorization, sessions, roles, or tenant isolation.
- Secrets, such as keys, tokens, passwords, and certificates, or the place
  where they are stored.
- Input from a person or system that the work does not trust, when the
  input reaches a parser, a shell, SQL, a template, HTML, a file path, a
  URL, or deserialization. Input only from the person who runs a local tool
  is trusted. When the work shows that input to other people, for example on
  a page that they open, it is untrusted for them.
- Personal, customer, financial, or other sensitive data, also in logs,
  exports, caches, and error messages.
- Network exposure: endpoints, ports, listeners, firewall rules, CORS, and
  public storage.
- Privileges: IAM policies, RBAC, file modes, sudo, service users,
  sandboxes, and CI tokens.
- The supply chain: new dependencies, package sources, flake inputs, binary
  caches, CI actions, and install scripts.
- Cryptography, randomness, TLS, or signature checks.
- Agent instructions or tools that read untrusted content or act with the
  permissions of the user.

A plan with a Security section is security-relevant. To find the changed
files, read `git status --porcelain` and the file list of the commits that
belong to the work, for example with `git log --stat`. If you are not sure,
treat the work as security-relevant.

Add these baseline criteria with this text:

- `B1`: The work adds no secret value, such as a key, a token, a password,
  or a private key, to tracked files or to its commits.
- `B2`: The work does not disable or bypass a security control, such as an
  authentication or authorization check, TLS or certificate verification,
  input validation, a sandbox, or a signature check, unless the source
  allows it.
- `B3`: The work does not widen access beyond what the source states, for
  example with a new listener, a public endpoint, a firewall or CORS
  opening, a wildcard permission, or a broader file mode or role.
