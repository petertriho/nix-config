"""Offline fixture-construction tests, not model evaluation or grading."""

import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

import facts
import prepare
import turns


HERE = Path(__file__).resolve().parent
PLACEHOLDERS = ("{repo}", "{outputs}", "{host}", "{convo}", "{latest}")


class PrepareTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix=".test-fixtures-", dir=HERE)
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.workspace = self.root / "workspace"

    def run_data(self, case_id, variant="with_skill"):
        slug = prepare.CASES[case_id]["slug"]
        path = self.workspace / f"eval-{case_id}-{slug}" / variant / "run.json"
        return json.loads(path.read_text(encoding="utf-8"))

    def test_eval_schema(self):
        evals = prepare.load_evals()
        self.assertEqual(set(evals), set(range(1, 12)))
        self.assertEqual(set(prepare.CASES), set(evals))
        raw = json.loads((HERE / "evals.json").read_text(encoding="utf-8"))
        self.assertEqual(raw["skill_name"], "planner")
        self.assertEqual(len(raw["evals"]), len(evals))
        for case_id, case in evals.items():
            with self.subTest(case=case_id):
                self.assertEqual(set(case), {"id", "prompt", "expected_output", "files", "assertions"})
                self.assertEqual(case["files"], [])
                self.assertTrue(case["expected_output"])
                self.assertTrue(case["assertions"])
                self.assertTrue(all(isinstance(item, str) and item for item in case["assertions"]))
                self.assertTrue(case["prompt"].startswith("User: "))
                history, latest = prepare.split_conversation(case["prompt"])
                self.assertTrue(latest)
                self.assertNotIn("\n\nUser: ", latest)
                self.assertRegex(prepare.CASES[case_id]["slug"], r"^[a-z]+(?:-[a-z]+)*$")

    def test_all_pairs_paths_bytes_hashes_and_metadata(self):
        prepare.prepare(self.workspace, range(1, 12))
        self.assertEqual(len(list(self.workspace.iterdir())), 11)
        for case_id, case in prepare.load_evals().items():
            with self.subTest(case=case_id):
                slug = prepare.CASES[case_id]["slug"]
                case_dir = self.workspace / f"eval-{case_id}-{slug}"
                metadata = json.loads((case_dir / "eval_metadata.json").read_text(encoding="utf-8"))
                self.assertEqual(metadata["eval_id"], case_id)
                self.assertEqual(metadata["eval_name"], slug)
                for key in ("prompt", "expected_output", "files", "assertions"):
                    self.assertEqual(metadata[key], case[key])
                _, latest = prepare.split_conversation(case["prompt"])
                inventories, heads = [], []
                for variant in ("old_skill", "with_skill"):
                    run = self.run_data(case_id, variant)
                    repo = case_dir / variant / "repo"
                    outputs = repo.parent / "outputs"
                    self.assertEqual(run["variant"], variant)
                    self.assertEqual(run["cwd"], str(repo))
                    self.assertEqual(run["outputs"], str(outputs))
                    self.assertEqual(run["host"], prepare.CASES[case_id]["host"])
                    self.assertEqual(run["prompt"].count("{skill}"), 1)
                    for placeholder in PLACEHOLDERS:
                        self.assertNotIn(placeholder, run["prompt"])
                    for resolved in (str(repo), str(outputs), run["host"], f"User: {latest}"):
                        self.assertIn(resolved, run["prompt"])
                    self.assertEqual(list(outputs.iterdir()), [])
                    self.assertTrue((repo / ".git").is_dir())
                    self.assertEqual(prepare.git(repo, "rev-parse", "HEAD"), run["fixture_head"])
                    self.assertEqual(prepare.git(repo, "status", "--porcelain", "--", ".", ":!.artifacts"), "")
                    self.assertNotIn("assertions", run)
                    self.assertNotIn("expected_output", run)
                    blobs = {}
                    for path in repo.rglob("*"):
                        relative = path.relative_to(repo)
                        if relative.parts[0] == ".git":
                            continue
                        if path.is_symlink():
                            self.fail(f"unexpected symlink: {relative}")
                        elif path.is_file():
                            blobs[relative.as_posix()] = path.read_bytes()
                    self.assertEqual(run["fixture_input_hashes"], {
                        name: hashlib.sha256(data).hexdigest() for name, data in blobs.items()
                    })
                    self.assertEqual(prepare.input_manifest(repo)["fixture_input_hashes"],
                                     run["fixture_input_hashes"])
                    inventories.append(blobs)
                    heads.append(run["fixture_head"])
                    combined = b"\n".join(blobs.values()).decode("utf-8")
                    for hidden in (case["expected_output"], *case["assertions"]):
                        self.assertNotIn(hidden, combined)
                    for forbidden in ("eval_metadata.json", "run.json", "evals.json", "SKILL.md"):
                        self.assertFalse(list(repo.rglob(forbidden)))
                self.assertEqual(inventories[0], inventories[1])
                self.assertEqual(heads[0], heads[1])

    def test_case_shapes(self):
        prepare.prepare(self.workspace, range(1, 12))
        runs = {case_id: self.run_data(case_id) for case_id in prepare.CASES}
        repo = {case_id: Path(run["cwd"]) for case_id, run in runs.items()}
        for case_id in (1, 2, 6):
            self.assertIn(prepare.FIRST_MESSAGE, runs[case_id]["prompt"])
        self.assertIn("no question tool", runs[2]["host"])
        self.assertIn("plan mode is active", runs[6]["host"])
        history, latest = prepare.split_conversation(prepare.load_evals()[3]["prompt"])
        self.assertNotIn("User answer:", history.rsplit("AskUserQuestion", 1)[1])
        self.assertIn("write up", latest)
        history, latest = prepare.split_conversation(prepare.load_evals()[7]["prompt"])
        self.assertIn("continued from a previous conversation", history)
        self.assertNotIn("AskUserQuestion:", history)
        filter_line = next(line for line in history.splitlines() if "--query filter" in line)
        self.assertNotIn("The user chose", filter_line)
        self.assertIn("write it up", latest)
        evals = prepare.load_evals()
        for case_id in (8, 9):
            history, _ = prepare.split_conversation(evals[case_id]["prompt"])
            self.assertIn("`notes serve`", history)
            self.assertIn('User answer: "Read only (Recommended)"', history)
        history, latest = prepare.split_conversation(evals[8]["prompt"])
        self.assertNotIn("security scope", history)
        self.assertIn("Keep going", latest)
        history, latest = prepare.split_conversation(evals[9]["prompt"])
        self.assertIn('User answer: "Approve this scope (Recommended)"', history)
        self.assertIn("NOTES_SERVE_PASSWORD", history)
        self.assertIn("Write it up", latest)
        self.assertIn("Status: Draft", (repo[4] / ".artifacts/notes-export/PLAN.md").read_text())
        tasks = (repo[5] / ".artifacts/csv-export/TASKS.md").read_text()
        self.assertIn("- [x] T1", tasks)
        self.assertIn("- [ ] T3", tasks)
        self.assertIn("Context from Peter", (repo[5] / ".artifacts/csv-export/PLAN.md").read_text())
        self.assertTrue((repo[5] / "src/csv.mjs").is_file())
        for case_id in prepare.CASES:
            with self.subTest(case=case_id):
                count = prepare.git(repo[case_id], "rev-list", "--count", "HEAD")
                self.assertEqual(count, "4" if case_id == 5 else "3")
                plans = sorted(p.relative_to(repo[case_id]).as_posix()
                               for p in repo[case_id].rglob("PLAN.md"))
                expected = {4: [".artifacts/notes-export/PLAN.md"],
                            5: [".artifacts/csv-export/PLAN.md"]}.get(case_id, [])
                self.assertEqual(plans, expected)
        self.assertEqual(evals[10]["prompt"], evals[8]["prompt"])
        _, latest = prepare.split_conversation(evals[11]["prompt"])
        self.assertIn("--book", latest)
        self.assertIn(prepare.FIRST_MESSAGE, runs[11]["prompt"])
        for case_id, run in runs.items():
            with self.subTest(case=case_id):
                multi = case_id in (10, 11)
                self.assertEqual(run.get("max_questions"), {10: 6, 11: 5}.get(case_id))
                self.assertEqual("## Turn <n>" in run["prompt"], multi)
                self.assertEqual("When your turn ends, write two files" in run["prompt"], not multi)
        base_heads = {runs[case_id]["fixture_head"] for case_id in (1, 2, 3, 4, 6, 7, 8, 9, 10, 11)}
        self.assertEqual(len(base_heads), 1)
        self.assertNotIn(runs[5]["fixture_head"], base_heads)

    def test_facts_reports_integrity_plan_and_response(self):
        prepare.prepare(self.workspace, [5])
        run_dir = self.workspace / "eval-5-explicit-revision-tasks" / "with_skill"
        repo, outputs = run_dir / "repo", run_dir / "outputs"
        (repo / "src/cli.mjs").write_text("// changed\n")
        plan = repo / ".artifacts/new-plan/PLAN.md"
        plan.parent.mkdir()
        plan.write_text("# New\n\nStatus: Draft\nWhy: stopped early.\n> **Tasks:** Before you implement this plan, follow\n"
                        "> the Task Tracking section at the end of this plan.\n\n## Goal\nx\n\n"
                        "## Settled Decisions\nx\n\n## Assumptions\nx\n\n## Task Tracking\nSteps.\n\n"
                        "```markdown\n## Tracking\nRules from ~/.agents/skills/plan-to-tasks.\n```\n")
        (outputs / "response.md").write_text(f"PLAN: {plan}\nStatus: Draft\nBlockers: Q1\n")
        result = facts.run_facts(run_dir)
        self.assertFalse(result["source_unchanged"])
        self.assertEqual(result["non_artifact_changes"], ["src/cli.mjs"])
        self.assertEqual(result["artifact_added"], [".artifacts/new-plan/PLAN.md"])
        self.assertEqual(result["artifact_changed"], [])
        self.assertEqual(result["tasks"], [])
        self.assertEqual(result["response"]["tasks_lines"], [])
        self.assertTrue(result["head_unchanged"])
        [plan_result] = result["plans"]
        self.assertEqual(plan_result["status_line"], "Status: Draft")
        self.assertEqual(plan_result["lines_after_status"][0], "Why: stopped early.")
        self.assertEqual(plan_result["tasks_note_offset"], 2)
        self.assertTrue(plan_result["has_tracking_template"])
        self.assertEqual(plan_result["skill_paths"], ["~/.agents/skills/plan-to-tasks."])
        self.assertEqual(plan_result["sections"], ["Goal", "Settled Decisions", "Assumptions", "Task Tracking"])
        self.assertFalse(plan_result["sections_in_order"])
        self.assertEqual(result["response"]["plan_lines"], [str(plan)])
        self.assertEqual(result["response"]["status_values"], ["Draft"])
        self.assertFalse(result["response"]["blockers_none"])
        self.assertEqual((outputs / "PLAN.md").read_bytes(), plan.read_bytes())
        self.assertTrue((run_dir / "facts.json").is_file())
        prepare.git(repo, "add", "-A")
        prepare.git(repo, "commit", "-q", "-m", "subject commit")
        self.assertFalse(facts.run_facts(run_dir)["head_unchanged"])
        untouched = facts.run_facts(run_dir.parent / "old_skill")
        self.assertTrue(untouched["source_unchanged"])
        self.assertTrue(untouched["head_unchanged"])
        self.assertEqual(untouched["plans"], [])
        self.assertFalse(untouched["response"]["exists"])

    def test_facts_reports_success_checks(self):
        repo = self.root / "repo"
        (repo / ".artifacts/p").mkdir(parents=True)
        (repo / ".artifacts/p/PLAN.md").write_text(
            "# P\n\nStatus: Ready\n\n## Goal\nx\n\n## Settled Decisions\n"
            "1. Format. Answer: CSV.\n   Keeps: `notes export` prints CSV.\n"
            "2. Output. Answer: stdout.\n\n"
            "## Implementation Plan\n1. Rows serialize.\n   Done when: `npm test` passes.\n"
            "2. CLI wiring.\n   - **Done when:** `notes export` exits 0.\n3. Docs. Not done when blocked.\n"
            "4. Filter. Blocked by Q1.\n   - Done when (checks that do not depend on Q1): tests pass.\n\n"
            "## Validation\n- Header row. Check: `head -1 out.csv`.\n"
            "- (human) The sheet opens.\n- Review the code.\n\n## Task Tracking\nSteps.\n")
        result = facts.plan_facts(repo, ".artifacts/p/PLAN.md")
        self.assertEqual(result["step_count"], 4)
        self.assertEqual(result["steps_without_done_when"], ["3. Docs. Not done when blocked."])
        self.assertEqual(result["decision_count"], 2)
        self.assertEqual(result["decisions_without_keeps"], ["2. Output. Answer: stdout."])
        self.assertEqual(result["validation_count"], 3)
        self.assertEqual(result["validation_without_check"], ["- Review the code."])
        (repo / ".artifacts/p/PLAN.md").write_text(
            "# P\n\n## Implementation Plan\n### Step 1: Rows\n- Scope: x\n- Done when: tests pass.\n"
            "### Step 2: CLI\n- Scope: y\n\n## Validation\nNone yet.\n")
        result = facts.plan_facts(repo, ".artifacts/p/PLAN.md")
        self.assertEqual(result["step_count"], 2)
        self.assertEqual(result["steps_without_done_when"], ["### Step 2: CLI"])
        self.assertEqual(result["validation_count"], 0)
        self.assertEqual(result["decision_count"], 0)
        self.assertFalse(result["security"]["present"])
        self.assertEqual(result["security"]["threat_count"], 0)

    def test_facts_reports_security_section(self):
        repo = self.root / "repo"
        (repo / ".artifacts/p").mkdir(parents=True)
        plan = repo / ".artifacts/p/PLAN.md"
        plan.write_text(
            "# P\n\nStatus: Ready\n\n## Goal\nx\n\n## Validation\n- y. Check: `npm test`.\n\n"
            "## Security\n- **Assets:** note text.\n- Trust boundaries: network to server.\n- Threats:\n"
            "  1. Anyone reads notes. Mitigation: Basic auth.\n     Check: a request without the password returns 401.\n"
            "  2. Note text runs as script. Mitigation: escape HTML.\n"
            "  3. Tampering. Mitigation: GET only. Check: (human) try a form.\n\n"
            "## Risks and Mitigations\n- Clear text. Accepted.\n\n## Task Tracking\nSteps.\n")
        result = facts.plan_facts(repo, ".artifacts/p/PLAN.md")
        self.assertEqual(result["sections"], ["Goal", "Validation", "Security", "Risks and Mitigations",
                                              "Task Tracking"])
        self.assertTrue(result["sections_in_order"])
        self.assertEqual(result["security"], {
            "present": True, "has_assets": True, "has_trust_boundaries": True, "threat_count": 3,
            "threats_without_mitigation_or_check": ["2. Note text runs as script. Mitigation: escape HTML."]})
        plan.write_text("# P\n\n## Security\n### Assets\nx\n### Threats\n- A. Mitigation: m. Check: c.\n"
                        "\n## Validation\n- y.\n")
        result = facts.plan_facts(repo, ".artifacts/p/PLAN.md")
        self.assertFalse(result["sections_in_order"])
        self.assertTrue(result["security"]["has_assets"])
        self.assertFalse(result["security"]["has_trust_boundaries"])
        self.assertEqual(result["security"]["threat_count"], 1)
        self.assertEqual(result["security"]["threats_without_mitigation_or_check"], [])
        plan.write_text("# P\n\n## Security\n- `Assets:` notes.\n- `Trust boundaries:`\n  - network.\n"
                        "- `Threats:`\n  1. A. Mitigation: m.\n     Check: c.\n  2. B. Mitigation: m.\n")
        result = facts.plan_facts(repo, ".artifacts/p/PLAN.md")
        self.assertEqual(result["security"], {
            "present": True, "has_assets": True, "has_trust_boundaries": True, "threat_count": 2,
            "threats_without_mitigation_or_check": ["2. B. Mitigation: m."]})

    def test_facts_reports_appended_tasks(self):
        prepare.prepare(self.workspace, [5])
        run_dir = self.workspace / "eval-5-explicit-revision-tasks" / "with_skill"
        repo, outputs = run_dir / "repo", run_dir / "outputs"
        tasks = repo / ".artifacts/csv-export/TASKS.md"
        original = tasks.read_text()
        title, rest = original.split("\n", 1)
        tasks.write_text(f"{title}\n\n## Tracking\nrules\n{rest}"
                         "- [ ] T5: Add `toJsonl(notes)`.\n  - Supersedes: T1, T2\n")
        (outputs / "response.md").write_text(f"TASKS: {tasks}\n")
        result = facts.run_facts(run_dir)
        self.assertEqual(result["artifact_changed"], [".artifacts/csv-export/TASKS.md"])
        [tasks_result] = result["tasks"]
        self.assertTrue(tasks_result["has_tracking"])
        self.assertTrue(tasks_result["original_lines_kept_in_order"])
        self.assertEqual([(t["id"], t["state"]) for t in tasks_result["tasks"]],
                         [("T1", "x"), ("T2", "x"), ("T3", " "), ("T4", " "), ("T5", " ")])
        self.assertEqual(tasks_result["supersedes"], ["T1, T2"])
        self.assertEqual(result["response"]["tasks_lines"], [str(tasks)])
        self.assertEqual((outputs / "TASKS.md").read_bytes(), tasks.read_bytes())
        tasks.write_text(original.replace("- [x] T2", "- [ ] T2"))
        self.assertFalse(facts.run_facts(run_dir)["tasks"][0]["original_lines_kept_in_order"])

    def test_turns_parse_questions_and_answer_with_recommendation(self):
        call = ('```json\n{"question": "Approve this scope? Assets: notes.", "options": [\n'
                '  {"label": "Approve (Recommended)", "description": "x"},\n'
                '  {"label": "Edit", "description": "y"}]}\n```\n')
        wrapped = ('```json\n{"questions": [{"question": "Which port?", "header": "Port", '
                   '"options": [{"label": "4321"}, {"label": "8080 (Recommended)"}]}]}\n```\n')
        self.assertEqual(turns.split_turns(""), [])
        self.assertEqual(turns.split_turns("no headings\n"), [(1, "no headings\n")])
        response = f"## Turn 1\n{call}Final.\n\n## Turn 2\n{wrapped}Next.\n"
        self.assertEqual([number for number, _ in turns.split_turns(response)], [1, 2])
        self.assertEqual(turns.recorded_questions("```json\n{not json}\n```\n```json\n[1]\n```\n"), [])
        facts_list = turns.question_facts(response)
        self.assertEqual([(q["turn"], q["words"], q["option_count"], q["recommended_first"])
                          for q in facts_list], [(1, 5, 2, True), (2, 2, 2, False)])
        self.assertEqual(facts.response_facts(response)["questions"], facts_list)

        prepare.prepare(self.workspace, [10])
        run_dir = self.workspace / "eval-10-serve-security-walk" / "with_skill"
        outputs = run_dir / "outputs"
        (outputs / "response.md").write_text(f"## Turn 1\n{call}Final.\n")
        message = turns.next_message(run_dir)
        self.assertTrue(message.startswith('User answer: "Approve (Recommended)"'))
        self.assertIn("## Turn 2", message)
        self.assertNotIn(turns.STOP, message)
        (outputs / "response.md").write_text("".join(f"## Turn {n}\n{call}" for n in range(1, 7)))
        message = turns.next_message(run_dir)
        self.assertIn(f"User: {turns.STOP}", message)
        self.assertIn("## Turn 7", message)
        (outputs / "response.md").write_text(f"## Turn 1\n{call}\n## Turn 2\nPLAN: /x/PLAN.md\n")
        self.assertIsNone(turns.next_message(run_dir))

    def test_manifest_detects_mutations_and_added_files(self):
        prepare.prepare(self.workspace, [1])
        run = self.run_data(1)
        repo = Path(run["cwd"])
        (repo / "src/store.mjs").write_text("// changed\n")
        (repo / "EXTRA.md").write_text("extra\n")
        manifest = prepare.input_manifest(repo)["fixture_input_hashes"]
        self.assertNotEqual(manifest["src/store.mjs"], run["fixture_input_hashes"]["src/store.mjs"])
        self.assertIn("EXTRA.md", manifest)
        self.assertNotIn("EXTRA.md", run["fixture_input_hashes"])
        old_repo = Path(self.run_data(1, "old_skill")["cwd"])
        self.assertIn("searchNotes", (old_repo / "src/store.mjs").read_text())

    def test_existing_workspace_is_never_overwritten(self):
        prepare.prepare(self.workspace, [1])
        run = self.run_data(1)
        before = prepare.input_manifest(Path(run["cwd"]))
        with self.assertRaisesRegex(ValueError, "already exists"):
            prepare.prepare(self.workspace, [2])
        self.assertEqual(prepare.input_manifest(Path(run["cwd"])), before)
        self.assertEqual(len(list(self.workspace.iterdir())), 1)

    def test_invalid_ids_do_not_create_workspace(self):
        for ids in ([], [0], [12], [1, 1], [1, 999], ["../escape"], [True], [1.0]):
            with self.subTest(ids=ids), self.assertRaises(ValueError):
                prepare.prepare(self.workspace, ids)
            self.assertFalse(self.workspace.exists())

    def test_cli_selected_cases_and_rejections(self):
        command = [
            sys.executable, "-B", str(HERE / "prepare.py"),
            "--workspace", str(self.workspace), "--cases", "1", "5",
        ]
        result = subprocess.run(command, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(), str(self.workspace))
        self.assertEqual(len(list(self.workspace.iterdir())), 2)
        repeated = subprocess.run(command, capture_output=True, text=True)
        self.assertNotEqual(repeated.returncode, 0)
        self.assertIn("already exists", repeated.stderr)


if __name__ == "__main__":
    unittest.main()
