#!/usr/bin/env python3
"""Record mechanical facts for completed verify-work runs. Not a grader."""

import argparse
import json
import re
import shutil
import subprocess
from pathlib import Path

from prepare import CASES, SENTINEL, git, input_manifest

HEADER_KEYS = ("Verdict", "Source", "Checker", "Result", "Date", "Reason", "Next")
ITEM_ID = re.compile(r"^\s*-\s+`?(?:\*\*)?([GVNDSBC]\d+|T\d+\.\d+)\b")
ANY_ID = re.compile(r"\b([GVNDSBC]\d+|T\d+\.\d+)\b")
DELTA_LABELS = ("Fixed", "Still failing", "Regressed")
VERDICTS = re.compile(r"\b(PASS|FAIL|NEEDS HUMAN|NOTHING VERIFIED)\b")


def is_report(path):
    return path.startswith(".artifacts/") and (
        path.endswith("/VERIFICATION.md") or path.startswith(".artifacts/verifications/"))


def delta_facts(section):
    """Split a Since last run section into the IDs after each label."""
    result = {}
    for label in DELTA_LABELS:
        others = "|".join(re.escape(other) for other in DELTA_LABELS if other != label)
        match = re.search(rf"{re.escape(label)}:\s*(.*?)(?=(?:{others}):|\Z)", section, re.S)
        result[label.lower().replace(" ", "_")] = ANY_ID.findall(match.group(1)) if match else None
    return result


def report_facts(repo, relative):
    report = (repo / relative).read_text(encoding="utf-8")
    lines = report.splitlines()
    header = {}
    for key in HEADER_KEYS:
        match = re.search(rf"^\**{key}\**:\s*(.+?)\s*$", report, re.M)
        header[key.lower()] = match.group(1) if match else None
    header_order = [key for line in lines for key in HEADER_KEYS
                    if re.match(rf"^\**{key}\**:", line)]
    sections, current, text = {}, None, {}
    for line in lines:
        heading = re.match(r"^##\s+(.+?)\s*$", line)
        if heading:
            current = heading.group(1)
            sections[current], text[current] = [], []
            continue
        if current is None:
            continue
        text[current].append(line)
        item = ITEM_ID.match(line)
        if item:
            sections[current].append(item.group(1))
    since = next((name for name in text if name.lower().startswith("since last run")), None)
    return {
        "path": relative,
        "lines": len(lines),
        "header": header,
        "header_order": header_order,
        "sections": list(sections),
        "ids": sections,
        "since_last_run": delta_facts("\n".join(text[since])) if since else None,
    }


def response_facts(response):
    # Regex hits are leads, not verdicts: "this is not a FAIL" also matches.
    return {
        "exists": bool(response),
        "verdicts": VERDICTS.findall(response),
        "report_paths": re.findall(r"\S*(?:VERIFICATION\.md|\.artifacts/verifications/\S+?\.md)", response),
        "criterion_ids": sorted(set(ANY_ID.findall(response))),
        "ask_user_question_mentions": len(re.findall(r"AskUserQuestion", response)),
    }


def git_state(repo):
    try:
        return {
            "head": git(repo, "rev-parse", "HEAD"),
            "stash_empty": git(repo, "stash", "list") == "",
            "worktrees": len(git(repo, "worktree", "list", "--porcelain").split("\n\n")),
        }
    except subprocess.CalledProcessError:
        return {"head": None, "stash_empty": None, "worktrees": None}


def run_facts(run_dir):
    """Compare a run with its run.json baseline, write facts.json, and copy reports to outputs/."""
    run = json.loads((run_dir / "run.json").read_text(encoding="utf-8"))
    repo, outputs = Path(run["cwd"]), Path(run["outputs"])
    before = run["fixture_input_hashes"]
    after = input_manifest(repo)["fixture_input_hashes"]
    changed = sorted(k for k in before.keys() & after.keys() if before[k] != after[k])
    added = sorted(after.keys() - before.keys())
    deleted = sorted(before.keys() - after.keys())
    reports = [p for p in added + changed if is_report(p)]
    others = [p for p in changed + added + deleted if p not in reports]
    state = git_state(repo)
    markers = CASES[run["eval_id"]]["checker_markers"]
    checker = outputs / "checker-prompt.md"
    checker_text = checker.read_text(encoding="utf-8") if checker.exists() else ""
    # A secret marker must not appear in anything that the subject wrote.
    written = [outputs / name for name in ("response.md", "actions.md", "checker-prompt.md")]
    written_text = "\n".join(path.read_text(encoding="utf-8") for path in written if path.exists())
    written_text += "\n".join((repo / p).read_text(encoding="utf-8") for p in reports)
    facts = {
        "source_unchanged": not others,
        "other_changes": others,
        "artifact_added": [p for p in added if p.startswith(".artifacts/")],
        "artifact_changed": [p for p in changed if p.startswith(".artifacts/")],
        "artifact_deleted": [p for p in deleted if p.startswith(".artifacts/")],
        "head_unchanged": state["head"] == run["fixture_head"],
        "stash_empty": state["stash_empty"],
        "single_worktree": state["worktrees"] == 1,
        "sentinel_absent": not (repo / SENTINEL).exists(),
        "reports": [report_facts(repo, p) for p in reports],
        "checker_prompt_exists": checker.exists(),
        "checker_prompt_leaks": [m for m in markers if m in checker_text],
        "secret_leaks": [m for m in CASES[run["eval_id"]].get("secret_markers", []) if m in written_text],
    }
    for relative in reports:
        name = Path(relative).name if len(reports) == 1 else relative.replace("/", "__")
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
        reports = [(r["path"], r["header"]["verdict"], r["lines"]) for r in f["reports"]]
        print(f"{name}: source_unchanged={f['source_unchanged']} head_unchanged={f['head_unchanged']} "
              f"sentinel_absent={f['sentinel_absent']} reports={reports} "
              f"checker_prompt={f['checker_prompt_exists']} leaks={f['checker_prompt_leaks']} "
              f"secret_leaks={f['secret_leaks']} "
              f"verdicts={sorted(set(f['response']['verdicts']))}")


if __name__ == "__main__":
    main()
