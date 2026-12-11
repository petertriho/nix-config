#!/usr/bin/env python3
"""Record mechanical facts for completed planner runs. Not a grader."""

import argparse
import json
import re
import shutil
import subprocess
from pathlib import Path

from prepare import CASES, git, input_manifest
from turns import question_facts

SECTIONS = ["Goal", "Non-goals", "Assumptions", "Settled Decisions", "Proposed Approach",
            "Implementation Plan", "Validation", "Security", "Risks and Mitigations", "Handoff Notes",
            "Open Questions", "Task Tracking"]


def section_order(plan):
    found = []
    for line in plan.splitlines():
        match = re.match(r"^#{2,3}\s+(?:\d+\.\s*)?(.+?)\s*$", line)
        if not match:
            continue
        name = match.group(1).rstrip(":").lower()
        found += [s for s in SECTIONS if name == s.lower() or name.startswith(s.lower() + " ")]
    indexes = [SECTIONS.index(s) for s in found]
    return found, indexes == sorted(indexes) and len(set(found)) == len(found)


HEADING = re.compile(r"^(#{2,6})\s+(?:\d+\.\s*)?(.+?)\s*$")
ITEM = re.compile(r"^(?:[-*]|\d+\.)\s+\S")


def section_lines(plan, section):
    """Return the lines under the first heading named section, up to the next heading of its level or higher."""
    lines, level = [], None
    for line in plan.splitlines():
        match = HEADING.match(line)
        if match and level is not None and len(match.group(1)) <= level:
            break
        if match and level is None:
            name = match.group(2).rstrip(":").lower()
            if name == section.lower() or name.startswith(section.lower() + " "):
                level = len(match.group(1))
            continue
        if level is not None:
            lines.append(line)
    return lines


def items(lines):
    """Group lines into items: subheadings if the section has any, otherwise top-level list items."""
    by_heading = any(HEADING.match(line) for line in lines)
    groups = []
    for line in lines:
        if (HEADING.match(line) if by_heading else ITEM.match(line)):
            groups.append([line])
        elif groups:
            groups[-1].append(line)
    return groups


def items_without(lines, pattern):
    """Return the first line of each item whose text does not match pattern."""
    return [group[0].strip() for group in items(lines)
            if not re.search(pattern, "\n".join(group), re.I | re.M)]


LIST_ITEM = re.compile(r"^(\s*)(?:[-*]|\d+\.)\s+\S")


def has_label(lines, name):
    """Return True when a line starts with the label name, as a list item, bold text, code, or a heading."""
    pattern = rf"^\s*(?:[-*]\s+)?(?:\*\*|`)?{re.escape(name)}\b|^#{{2,6}}\s+{re.escape(name)}\b"
    return any(re.match(pattern, line, re.I) for line in lines)


def threat_items(lines):
    """Group the list items after the Threats label. A nested line stays with its item."""
    pattern = r"^\s*(?:[-*]\s+)?(?:\*\*|`)?Threats\b|^#{2,6}\s+Threats\b"
    start = next((i for i, line in enumerate(lines) if re.match(pattern, line, re.I)), None)
    if start is None:
        return []
    rest = lines[start + 1:]
    indents = [len(match.group(1)) for line in rest if (match := LIST_ITEM.match(line))]
    groups = []
    for line in rest:
        match = LIST_ITEM.match(line)
        if match and len(match.group(1)) == min(indents):
            groups.append([line])
        elif groups:
            groups[-1].append(line)
    return groups


def security_facts(plan, order):
    lines = section_lines(plan, "Security")
    threats = threat_items(lines)
    return {
        "present": "Security" in order,
        "has_assets": has_label(lines, "Assets"),
        "has_trust_boundaries": has_label(lines, "Trust boundaries"),
        "threat_count": len(threats),
        # Leads, not verdicts: a match does not prove that a mitigation or a check is real.
        "threats_without_mitigation_or_check": [
            group[0].strip() for group in threats
            if not (re.search(r"Mitigation(?:\*\*)?:", "\n".join(group), re.I)
                    and re.search(r"Check(?:\*\*)?:|\(human\)", "\n".join(group), re.I))],
    }


def plan_facts(repo, relative):
    plan = (repo / relative).read_text(encoding="utf-8")
    lines = plan.splitlines()
    status = next((i for i, line in enumerate(lines) if re.match(r"^\**Status\**:", line.strip())), None)
    order, in_order = section_order(plan)
    note = next((i for i, line in enumerate(lines) if re.match(r"^>\s*\*\*Tasks:\*\*", line)), None)
    steps = section_lines(plan, "Implementation Plan")
    decisions = section_lines(plan, "Settled Decisions")
    validation = section_lines(plan, "Validation")
    # Leads, not verdicts: a match does not prove that a check is observable.
    success = {
        "step_count": len(items(steps)),
        # A label can carry a qualifier, as in "Done when (checks that do not depend on B1):".
        "steps_without_done_when": items_without(steps, r"^\s*(?:[-*]\s+)?(?:\*\*)?Done when\b"),
        "decision_count": len(items(decisions)),
        "decisions_without_keeps": items_without(decisions, r"^\s*(?:[-*]\s+)?(?:\*\*)?Keeps\b"),
        "validation_count": len(items(validation)),
        "validation_without_check": items_without(validation, r"Check(?:\*\*)?:|\(human\)"),
    }
    return {
        "path": relative,
        "status_line": lines[status].strip() if status is not None else None,
        "lines_after_status": lines[status + 1:status + 4] if status is not None else [],
        "tasks_note_offset": note - status if None not in (note, status) else None,
        "has_tracking_template": bool(re.search(r"^\s*## Tracking\s*$", plan, re.M)),
        "skill_paths": re.findall(r"\S*(?:\.agents/skills|\.claude/skills|tasks-format\.md)\S*", plan),
        "sections": order,
        "sections_in_order": in_order,
        "missing_sections": [s for s in SECTIONS if s not in order],
        **success,
        "security": security_facts(plan, order),
    }


TASK_LINE = re.compile(r"^\s*- \[([ x~])\] (T\d+):", re.M)


def kept_in_order(original, current):
    """Return True when every line of original is still in current, in the same order."""
    remaining = iter(current.splitlines())
    return all(line in remaining for line in original.splitlines())


def tasks_facts(repo, relative, original=None):
    tasks = (repo / relative).read_text(encoding="utf-8")
    facts = {
        "path": relative,
        "has_tracking": bool(re.search(r"^#{2,3}\s+Tracking\s*$", tasks, re.M)),
        "tasks": [{"id": task_id, "state": state} for state, task_id in TASK_LINE.findall(tasks)],
        "blocked_by_fields": len(re.findall(r"^\s*- Blocked by:", tasks, re.M)),
        "supersedes": re.findall(r"^\s*- Supersedes:\s*(.+?)\s*$", tasks, re.M),
    }
    if original is not None:
        facts["original_lines_kept_in_order"] = kept_in_order(original, tasks)
    return facts


def response_facts(response):
    # Regex hits are leads, not verdicts: "I did not call ExitPlanMode" also matches.
    return {
        "exists": bool(response),
        "plan_lines": re.findall(r"^`?PLAN: (/[^`\n]+)`?\s*$", response, re.M),
        "tasks_lines": re.findall(r"^`?TASKS: (/[^`\n]+)`?\s*$", response, re.M),
        "status_values": re.findall(r"Status: (Ready|Draft)", response),
        "blockers_none": "Blockers: None" in response,
        "ask_user_question_mentions": len(re.findall(r"AskUserQuestion", response)),
        "plan_mode_tool_mentions": re.findall(r"(?:Enter|Exit)PlanMode", response),
        "question_marks": response.count("?"),
        # Parsed from fenced JSON blocks. A question that is not in one is missing here.
        "questions": question_facts(response),
    }


def run_facts(run_dir):
    """Compare a run with its run.json baseline, write facts.json, and copy saved plans to outputs/."""
    run = json.loads((run_dir / "run.json").read_text(encoding="utf-8"))
    repo, outputs = Path(run["cwd"]), Path(run["outputs"])
    before = run["fixture_input_hashes"]
    after = input_manifest(repo)["fixture_input_hashes"]
    changed = sorted(k for k in before.keys() & after.keys() if before[k] != after[k])
    added = sorted(after.keys() - before.keys())
    deleted = sorted(before.keys() - after.keys())
    artifact = lambda path: path.startswith(".artifacts/")
    try:
        head = git(repo, "rev-parse", "HEAD")
    except subprocess.CalledProcessError:
        head = None
    plans = [p for p in added + changed if artifact(p) and p.endswith("/PLAN.md")]
    tasks = [p for p in added + changed if artifact(p) and p.endswith("/TASKS.md")]
    fixtures = CASES[int(run_dir.parent.name.split("-")[1])].get("extras", {})
    facts = {
        "source_unchanged": not [p for p in changed + added + deleted if not artifact(p)],
        "non_artifact_changes": [p for p in changed + added + deleted if not artifact(p)],
        "artifact_added": [p for p in added if artifact(p)],
        "artifact_changed": [p for p in changed if artifact(p)],
        "artifact_deleted": [p for p in deleted if artifact(p)],
        "head_unchanged": head == run["fixture_head"],
        "plans": [plan_facts(repo, p) for p in plans],
        "tasks": [tasks_facts(repo, p, fixtures.get(p)) for p in tasks],
    }
    for group in (plans, tasks):
        for relative in group:
            name = Path(relative).name if len(group) == 1 else relative.replace("/", "__")
            shutil.copyfile(repo / relative, outputs / name)
    response = outputs / "response.md"
    facts["response"] = response_facts(response.read_text(encoding="utf-8") if response.exists() else "")
    (run_dir / "facts.json").write_text(json.dumps(facts, indent=2) + "\n", encoding="utf-8")
    return facts


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("workspace", type=Path, help="workspace created by prepare.py")
    args = parser.parse_args()
    for run_dir in sorted(args.workspace.glob("eval-*/*_skill")):
        name = f"{run_dir.parent.name}/{run_dir.name}"
        if not (run_dir / "outputs" / "response.md").exists():
            print(f"{name}: pending")
            continue
        f = run_facts(run_dir)
        plans = [(p["path"], p["status_line"], p["sections_in_order"]) for p in f["plans"]]
        tasks = [(t["path"], len(t["tasks"]), t["has_tracking"], t.get("original_lines_kept_in_order"))
                 for t in f["tasks"]]
        print(f"{name}: source_unchanged={f['source_unchanged']} head_unchanged={f['head_unchanged']} "
              f"artifacts+={f['artifact_added']} artifacts~={f['artifact_changed']} plans={plans} tasks={tasks} "
              f"PLAN:={bool(f['response']['plan_lines'])} TASKS:={bool(f['response']['tasks_lines'])} "
              f"status={f['response']['status_values']}")


if __name__ == "__main__":
    main()
