---
name: planner
description: Upgrade rough ideas, partial plans, feature concepts, product brainstorms, or implementation sketches into plans that are ready to execute or convert into formal specs. Use whenever the user wants to refine, stress-test, scope, harden, sequence, clarify, or prepare work for implementation, PRDs, spec-driven development, or agent/developer handoff.
---

## Rules

Apply these rules only to the current planning request. Respect the host's
permissions and higher-priority instructions.

- This skill is an interactive interview, not a one-shot answer.
- Do not output a plan or a list of steps until the interview ends.
- Do not use the host's built-in planning flow. In Claude Code, never call
  `EnterPlanMode` or `ExitPlanMode`.
- Save the plan as a file, not only as chat text.
- Do not implement the plan or commit changes.

## Preflight

Before the interview, check the host's visible mode and permissions.

If native plan mode is active, ask the user to switch to normal mode before
you continue. This skill must save the plan outside the host's native plan
file.

If the host denies a permission or blocks a write:

- Do not bypass the restriction.
- Tell the user what the host blocked.
- Wait for the user to resolve the restriction.
- If a write is blocked, keep the interview answers so that you can retry the
  save.

## Workflow

1. Read the project context first.
   - Before you ask questions, read the relevant code and recent commits.
     Also read the files and docs that the user references.
   - If the code can answer a question, read the code. Do not ask the user.
   - In a large codebase:
     - Use broad search or an exploration subagent to find related code and
       established patterns. For example, use opencode's `explore` or Claude
       Code's `Agent` with `subagent_type=Explore`.
     - Wait for each exploration result before you ask a question or save a
       plan that depends on it. If an exploration stops without a result,
       read the files yourself.
     - Verify the plan's claims with direct file evidence.
   - For a revision (the user asks you to change an identified plan):
     - Read the plan and any sibling `TASKS.md` before the interview.
     - Keep its settled decisions unless the user or new evidence changes
       them.
   - If the work is security-relevant (see Security Branch), also find the
     assets that it touches, the trust boundaries that it crosses, and the
     security patterns that the project already uses, such as an
     authentication middleware, a secret store, or a validation helper.
   - Skip code exploration only for product-only or purely conceptual
     requests.

2. Map the decision tree.
   - Include these branches: success criteria, scope, architecture, edge
     cases, failure modes, dependencies, sequencing, and accepted tradeoffs.
     If the work is security-relevant, also include the Security Branch.
   - Start with the success criteria, because they affect every later
     decision. Propose what done looks like as observable outcomes, each
     with its check: a command, a test, a file, a query, or a judgment by a
     person. Ask the user to approve or edit them. Keep each criterion about
     the result. Do not settle a choice that has real alternatives, such as
     a file format or the fields to include, inside the criteria. Ask about
     that choice in its own question. In a revision, start with the change, and update the success
     criteria that it affects.
   - Next, ask about the decision that has the most effect on later
     decisions. A security choice that limits the architecture, such as
     who can call a service, comes before the choices that depend on it.

3. Interview one question at a time.
   - Ask exactly one question in each turn. Use the host's question tool.
   - Include your recommendation and a short reason in every question.
   - When 2-3 viable approaches have different tradeoffs, prefer a
     multiple-choice question.
   - In Claude Code, use `AskUserQuestion` with 2-3 options. Put your
     recommended option first.
   - If the host has no question tool, ask in plain text. Then end your turn.
   - Wait for the answer before you continue.

4. Walk the decision tree depth-first.
   - Resolve dependencies between decisions before you move to sibling
     decisions.
   - When an answer opens a new branch, resolve that branch before you return
     to the parent decision.
   - Revisit a settled decision only when new information changes its
     tradeoff.
   - When an answer changes what done looks like, update the success
     criteria, and tell the user about the change in your next message.
   - Ask about an assumption instead of adopting it silently.

5. Apply YAGNI throughout.
   - Exclude scope that does not serve the goal.
   - Challenge premature generalization.

6. End the interview and assess readiness.
   - End the interview when all major branches are resolved, or when the user
     signals that they want to stop.
   - After the user stops the interview, do not ask more interview questions.
   - A blocker is an open question that blocks implementation.
   - Set `Status: Ready` only when all of these conditions are true:
     - The major decisions are settled.
     - No blocker remains.
     - Each Goal outcome has at least one Validation item.
     - Each threat in the Security section has a mitigation that the user
       approved, and a check.
   - If the interview stopped early, or if a blocker remains, set
     `Status: Draft`.
   - If the user did not approve the success criteria, say so in Handoff
     Notes. This alone does not block `Ready`.
   - A recommendation without the user's approval is a proposed default, not a
     settled decision. Stopping the interview does not approve unanswered
     recommendations.

7. Save the plan.
   - Use the `.artifacts/` directory in the project root. If there is no
     project root, use the working directory.
   - For a revision:
     - Use the existing path of the plan.
     - Read its latest contents before you edit it.
     - Keep the context that the user wrote and the decisions that the
       revision does not affect.
     - Add each missing `Done when:` or `Keeps:` line. Do not change a
       settled decision to do so.
     - In Handoff Notes, list the tasks that the revision invalidates.
   - For a new plan:
     - Save it to `.artifacts/<plan-name>/PLAN.md`. Use a short kebab-case
       `<plan-name>` that describes the goal.
     - If that directory exists, add an unused suffix such as `-2`, `-3`, or a
       timestamp.
     - Do not infer a revision from a matching goal or directory name.
   - Treat all other plans and artifacts as read-only. In a revision, you can
     also change the existing sibling `TASKS.md` of this plan (step 8).
   - Create the plan directory only if it does not exist.
   - Write the plan in the Final Plan Format.

8. Update existing tasks.
   - Do not create `TASKS.md`. The first agent that implements the plan
     creates it, as the Task Tracking section of the plan says, so that its
     tasks match the final plan.
   - In a revision, if a sibling `TASKS.md` exists, update it in one of these
     ways. Use the format in `../plan-to-tasks/references/tasks-format.md`.
     Resolve this path from the directory of this skill. In each task that
     you write, copy the `Done when` checks of its step into `Acceptance`.
     - **Replaced tasks.** Use this way if every task is open (`- [ ]`). No
       agent has started work. Write one open task for each step of the
       revised Implementation Plan. Keep the context that the user wrote.
       Read the file again immediately before you replace it. If a task is
       now claimed or done, append tasks instead.
     - **Appended tasks.** Use this way if a task is claimed (`- [~]`) or
       done (`- [x]`). Other agents can be working on the file at the same
       time:
       - Do not change or remove any existing task line or task block.
       - Read the file again immediately before each edit. Use exact-match
         edits, and never rewrite the whole file.
       - If the file has no Tracking section, add the template above the
         first task.
       - For each new step, and for each step that changes the work of an
         existing task, insert an open task after the last task. Use the next
         unused ID. List the existing tasks that it replaces in its
         `Supersedes` field, and name them in its `Why`.
       - Update Suggested Sequence with an edit to that section only.
   - Before you report success, verify the save:
     - Read the saved plan. Check its path, its status line, its Tasks note,
       its section order, and its Task Tracking section against the Final
       Plan Format.
     - Check that each Goal outcome has a Validation item, each
       Implementation Plan step has `Done when:`, and each Settled Decision
       has `Keeps:`.
     - If the plan has a Security section, check that each threat has
       `Mitigation:` and `Check:`, and that the `Done when:` line of a step
       has that check.
     - For a revision, compare the saved plan with the latest contents that
       you read. Check that the context that the user wrote and the decisions
       that the revision does not affect remain.
     - If you changed `TASKS.md`, check that it has the Tracking section, and
       that each Implementation Plan step has a task. For appended tasks, also
       check that every line of the `TASKS.md` that you read before your edits
       is still in the file, in the same order.
     - Check that you created or changed no file other than the plan and, in
       a revision, its existing `TASKS.md`.
     - If a check fails, fix the plan or the task file and repeat the checks.

## Security Branch

The work is security-relevant when it adds or changes one of these:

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

If none of these apply, skip this branch and omit the Security section. If
you are not sure, ask the user.

Walk this branch like the other branches, one question at a time:

1. Propose the scope of the branch, and ask the user to approve or edit it.
   The scope has the assets that the work must protect, the trust
   boundaries that it crosses, and the threats that it creates or changes.
   To find the threats, ask about each boundary: who can reach it, what
   input crosses it, what data leaves through it, what secrets and
   privileges the work needs, and what outside code it adds.
2. In the same question, propose the mitigation of each threat that has
   only one sensible mitigation. Use the security pattern of the project
   when one fits. Name the threats that later questions decide.
   Keep this question short, at most about 150 words: one short line for
   the assets, for each trust boundary, and for each threat. Leave the
   checks for the plan.
3. Ask one question for each other threat in scope, such as where a secret
   is stored or who can call an endpoint. Do not ask a second question about
   the same threat. If an answer adds a detail that has only one sensible
   choice, such as how to make a token, record it as a proposed default and
   state it in your next message, so that the user can change it.
4. If the user accepts a threat with no mitigation, record it as accepted
   in Risks and Mitigations. If the user puts a threat out of scope, record
   it in Non-goals.

Include only the threats that this work creates or changes. Do not add
protection against a threat that the work does not expose. Do not invent
compliance requirements. Ask about them.

For each mitigation, prefer a check that shows that an attack or a misuse
fails. Examples: a request without a token returns 401, a path with `..` is
rejected, and `git grep` finds no token value. Put the check in the
`Done when:` line of the step that adds the mitigation.

## Final Plan Format

Start the file with a title and `Status: Ready` or `Status: Draft`. For a
draft, state why the plan is not ready immediately below the status.

Below the status, and below the reason for a draft, add this Tasks note
without changes:

```markdown
> **Tasks:** Before you implement this plan, follow the Task Tracking
> section at the end of this plan.
```

Use these sections in this order. Omit a section only if it is clearly
irrelevant. Always include Task Tracking.

1. Goal: the desired outcomes. Write one observable outcome in each
   sentence. Describe the result, not the steps that produce it. Put the
   background and the reasons for the work in Handoff Notes.
2. Non-goals: the scope that the plan intentionally excludes.
3. Assumptions: the facts that the plan assumes, and the proposed defaults.
   Label each proposed default as not approved.
4. Settled Decisions:
   - For an interview decision, record the question, your recommendation, the
     user's actual answer, and the accepted tradeoff.
   - For a decision from the brief or an existing plan, cite that source. Do
     not invent interview history.
   - Do not include unanswered recommendations.
   - Give each decision a `Keeps:` line that states what a checker can
     confirm in the finished work, for example a behavior or a command
     result. If only a person can confirm it, start the line with
     `(human)`.
   - Record the answers about success criteria in Goal and Validation, not
     here.
5. Proposed Approach: the recommended design or product approach, and why it
   fits.
6. Implementation Plan:
   - Number the steps. Make each step a milestone that states the outcome
     it produces. Name the files and the Settled Decisions that apply, but
     do not script each edit.
   - Below each step, add a `Done when:` line with checks that can be
     observed: a command and its expected result, a test, a file, or a
     behavior. The implementer copies these checks into the acceptance
     checks of its task. For a blocked step, write
     `Done when: set after <blocker> is answered.`
   - For `Ready`, give ordered, executable steps. Do not invent major
     requirements.
   - For `Draft`, give the known steps. Do not invent requirements for
     unresolved decisions.
   - Beside each blocked step, name the blocker that blocks it. A step that
     depends on a blocked step is also blocked.
7. Validation: the success criteria of the whole plan.
   - Write each item as an observable result and its check:
     `<result>. Check: <command, test, file, or query>`.
   - If only a person can judge the result, start the item with `(human)`,
     and say what the person checks.
   - Do not list an activity, such as "review the code", without its pass
     condition.
8. Security: include this section only for security-relevant work.
   - `Assets:` the data, credentials, or access that the work must protect.
   - `Trust boundaries:` the places where people, systems, or input that
     the work does not trust meet the work.
   - `Threats:` a list. Write each item as
     `<threat>. Mitigation: <what the work does>. Check: <command, test, file, or query>`.
     If only a person can judge the result, start the check with
     `(human)`.
   - Do not repeat a Goal outcome here. Record the security questions and
     their answers in Settled Decisions, like the other interview
     decisions.
9. Risks and Mitigations: the main risks of failure, and how to reduce them.
10. Handoff Notes: context for the next agent, developer, or spec writer.
11. Open Questions:
    - Include only questions that affect scope, architecture, sequencing,
      risk, or implementation cost.
    - Separate blockers from nonblockers.
    - For each blocker, name the affected steps and the decision that
      unblocks them.
12. Task Tracking: write the text below without changes. Then add the
    Tracking template from `../plan-to-tasks/references/tasks-format.md` as a
    fenced `markdown` block. With this section, the plan refers to no skill
    file, so it works on any machine.

    ```markdown
    ## Task Tracking

    Track the implementation of this plan in `TASKS.md` beside this file.
    More than one agent can implement the plan at the same time.

    1. If `TASKS.md` exists, use it, and follow its Tracking section.
    2. Otherwise, write a task list that fits the Implementation Plan. Give
       each task a checkbox line `- [ ] T<n>: <title>`, a `Depends on` field,
       and an `Acceptance` field. Copy the `Done when` checks of its step
       into `Acceptance`. Do not weaken or drop a check. If the user has not
       answered the blocker of a step, add a `Blocked by` field to its task.
       Put the Tracking section below at the top of the file.
    3. Create the file with a command that fails if the file exists, for
       example with `set -o noclobber`. Another agent can create it at the
       same time. If the command fails, use the existing file.
    4. Claim your first task, as the Tracking section says.
    ```

## Final Response

After you verify the save, report:

- `PLAN: <absolute path>` on its own line.
- If you changed `TASKS.md`, `TASKS: <absolute path>` on its own line.
- `Status: Ready` or `Status: Draft`.
- A short summary of the settled decisions.
- The remaining blockers, or `Blockers: None` if there are none.
- After a revision with appended tasks, the IDs of the tasks that you added
  and the IDs that they supersede.

If the save or the verification fails, report the failure and the intended
paths. Do not include the `PLAN:` or `TASKS:` line.

End the planning request after this response.
