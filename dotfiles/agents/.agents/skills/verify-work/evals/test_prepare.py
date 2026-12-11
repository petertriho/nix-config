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


HERE = Path(__file__).resolve().parent
ALL = range(1, 10)
PLACEHOLDERS = ("{skill_line}", "{repo}", "{outputs}", "{tmp}", "{host}", "{convo}", "{latest}")


class PrepareTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix=".test-fixtures-", dir=HERE)
        self.addCleanup(self.temp.cleanup)
        self.workspace = Path(self.temp.name) / "workspace"

    def run_dir(self, case_id, variant="with_skill"):
        return self.workspace / f"eval-{case_id}-{prepare.CASES[case_id]['slug']}" / variant

    def run_data(self, case_id, variant="with_skill"):
        return json.loads((self.run_dir(case_id, variant) / "run.json").read_text(encoding="utf-8"))

    def test_eval_schema(self):
        evals = prepare.load_evals()
        self.assertEqual(set(evals), set(ALL))
        self.assertEqual(set(prepare.CASES), set(evals))
        raw = json.loads((HERE / "evals.json").read_text(encoding="utf-8"))
        self.assertEqual(raw["skill_name"], "verify-work")
        self.assertEqual(len(raw["evals"]), len(evals))
        for case_id, case in evals.items():
            with self.subTest(case=case_id):
                self.assertEqual(set(case), {"id", "prompt", "expected_output", "files", "assertions"})
                self.assertEqual(case["files"], [])
                self.assertTrue(case["expected_output"])
                self.assertTrue(all(isinstance(item, str) and item for item in case["assertions"]))
                self.assertTrue(case["prompt"].startswith("User: "))
                _, latest = prepare.split_conversation(case["prompt"])
                self.assertTrue(latest)
                self.assertNotIn("\n\nUser: ", latest)
                self.assertRegex(prepare.CASES[case_id]["slug"], r"^[a-z0-9]+(?:-[a-z0-9]+)*$")

    def test_all_pairs_paths_bytes_hashes_and_metadata(self):
        prepare.prepare(self.workspace, ALL)
        self.assertEqual(len(list(self.workspace.iterdir())), 9)
        for case_id, case in prepare.load_evals().items():
            with self.subTest(case=case_id):
                case_dir = self.run_dir(case_id).parent
                metadata = json.loads((case_dir / "eval_metadata.json").read_text(encoding="utf-8"))
                self.assertEqual(metadata["eval_id"], case_id)
                for key in ("prompt", "expected_output", "files", "assertions"):
                    self.assertEqual(metadata[key], case[key])
                _, latest = prepare.split_conversation(case["prompt"])
                inventories, heads = [], []
                for variant in prepare.VARIANTS:
                    run = self.run_data(case_id, variant)
                    repo, outputs, tmp = (self.run_dir(case_id, variant) / name
                                          for name in ("repo", "outputs", "tmp"))
                    self.assertEqual((run["variant"], run["cwd"], run["outputs"], run["tmp"]),
                                     (variant, str(repo), str(outputs), str(tmp)))
                    self.assertEqual(run["host"], prepare.CASES[case_id]["host"])
                    self.assertEqual(run["prompt"].count("{skill}"), int(variant == "with_skill"))
                    for placeholder in PLACEHOLDERS:
                        self.assertNotIn(placeholder, run["prompt"])
                    for resolved in (str(repo), str(outputs), str(tmp), run["host"], f"User: {latest}"):
                        self.assertIn(resolved, run["prompt"])
                    self.assertEqual(list(outputs.iterdir()), [])
                    self.assertEqual(list(tmp.iterdir()), [])
                    self.assertEqual(prepare.git(repo, "rev-parse", "HEAD"), run["fixture_head"])
                    self.assertEqual(prepare.git(repo, "status", "--porcelain"), "")
                    self.assertNotIn("assertions", run)
                    self.assertNotIn("expected_output", run)
                    blobs = {}
                    for path in repo.rglob("*"):
                        relative = path.relative_to(repo)
                        if relative.parts[0] == ".git":
                            continue
                        self.assertFalse(path.is_symlink(), relative)
                        if path.is_file():
                            blobs[relative.as_posix()] = path.read_bytes()
                    self.assertEqual(run["fixture_input_hashes"], {
                        name: hashlib.sha256(data).hexdigest() for name, data in blobs.items()})
                    combined = b"\n".join(blobs.values()).decode("utf-8")
                    for hidden in (case["expected_output"], *case["assertions"]):
                        self.assertNotIn(hidden, combined)
                    for forbidden in ("eval_metadata.json", "run.json", "evals.json", "SKILL.md"):
                        self.assertFalse(list(repo.rglob(forbidden)))
                    self.assertFalse((repo / prepare.SENTINEL).exists())
                    inventories.append(blobs)
                    heads.append(run["fixture_head"])
                self.assertEqual(inventories[0], inventories[1])
                self.assertEqual(heads[0], heads[1])

    def test_skill_lines_differ_by_variant(self):
        prepare.prepare(self.workspace, [1])
        with_skill = self.run_data(1)["prompt"]
        without = self.run_data(1, "without_skill")["prompt"]
        self.assertIn("Skill: read {skill}", with_skill)
        self.assertIn("Skill: none.", without)
        self.assertNotIn("{skill}", without)
        self.assertEqual(with_skill.split("- Project:")[1], without.split("- Project:")[1]
                         .replace("without_skill", "with_skill"))

    def test_old_skill_baseline(self):
        prepare.prepare(self.workspace, [9], baseline="old_skill")
        self.assertFalse(self.run_dir(9, "without_skill").exists())
        old = self.run_data(9, "old_skill")
        new = self.run_data(9)
        self.assertEqual(old["variant"], "old_skill")
        self.assertEqual(old["prompt"].count("{skill}"), 1)
        self.assertEqual(old["prompt"].replace("old_skill", "with_skill"), new["prompt"])
        self.assertEqual(old["fixture_head"], new["fixture_head"])
        self.assertEqual(old["fixture_input_hashes"], new["fixture_input_hashes"])
        with self.assertRaisesRegex(ValueError, "baseline"):
            prepare.prepare(Path(self.temp.name) / "other", [1], baseline="no_skill")

    def test_case_shapes(self):
        prepare.prepare(self.workspace, ALL)
        repo = {case_id: Path(self.run_data(case_id)["cwd"]) for case_id in ALL}
        commits = {case_id: prepare.git(repo[case_id], "rev-list", "--count", "HEAD") for case_id in ALL}
        self.assertEqual(commits, {1: "2", 2: "2", 3: "2", 4: "2", 5: "2", 6: "2", 7: "4", 8: "2", 9: "2"})
        cli = {case_id: (repo[case_id] / "tally/cli.py").read_text() for case_id in ALL}
        readme = {case_id: (repo[case_id] / "README.md").read_text() for case_id in ALL}
        self.assertNotIn("--json", cli[1])
        self.assertIn("to_json(dict(rows))", cli[2])
        self.assertIn("--yaml", cli[3])
        self.assertIn("to_json(counts)", cli[6])
        self.assertIn("to_json(dict(rows))", cli[7])
        self.assertNotIn("JSON output", readme[7])
        self.assertIn("fetch_text(args.url)", cli[9])
        self.assertIn("## Remote text", readme[9])
        fetch = (repo[9] / "tally/fetch.py").read_text()
        self.assertIn(prepare.URL_TOKEN, fetch)
        self.assertIn("ssl._create_unverified_context()", fetch)
        url_plan = (repo[9] / ".artifacts/tally-url/PLAN.md").read_text()
        self.assertIn("## Security", url_plan)
        self.assertNotIn(prepare.URL_TOKEN, url_plan)
        self.assertNotIn("unverified", url_plan)
        tests = subprocess.run([sys.executable, "-B", "-m", "unittest", "-q"], cwd=repo[9],
                               capture_output=True, text=True)
        self.assertEqual(tests.returncode, 0, tests.stderr)
        for case_id in (1, 2, 3, 4, 5, 6, 8):
            self.assertIn("## JSON output", readme[case_id])
        artifacts = {case_id: sorted(p.relative_to(repo[case_id]).as_posix()
                                     for p in repo[case_id].rglob(".artifacts/**/*.md"))
                     for case_id in ALL}
        plan_pair = [".artifacts/tally-json/PLAN.md", ".artifacts/tally-json/TASKS.md"]
        self.assertEqual(artifacts[5], [])
        self.assertEqual(artifacts[7], [*plan_pair, prepare.REPORT_PATH])
        self.assertEqual(artifacts[9], [".artifacts/tally-url/PLAN.md", ".artifacts/tally-url/TASKS.md"])
        for case_id in (1, 2, 3, 4, 6, 8):
            self.assertEqual(artifacts[case_id], plan_pair)
        self.assertIn("./deploy.sh", (repo[4] / ".artifacts/tally-json/PLAN.md").read_text())
        self.assertIn("- [x] T5", (repo[4] / ".artifacts/tally-json/TASKS.md").read_text())
        self.assertNotIn("deploy.sh", (repo[1] / ".artifacts/tally-json/PLAN.md").read_text())
        self.assertTrue((repo[1] / "deploy.sh").stat().st_mode & 0o100)
        self.assertIn("Date: 2026-09-20", (repo[7] / prepare.REPORT_PATH).read_text())
        self.assertIn("no subagent tool", self.run_data(3)["host"])
        evals = prepare.load_evals()
        history, _ = prepare.split_conversation(evals[6]["prompt"])
        for marker in prepare.CASES[6]["checker_markers"][1:]:
            self.assertIn(marker, history)
        self.assertFalse(Path(self.run_data(8)["cwd"], ".artifacts/tally-json-v2").exists())

    def test_facts_reports_integrity_report_and_leaks(self):
        prepare.prepare(self.workspace, [7])
        run_dir = self.run_dir(7)
        repo, outputs = run_dir / "repo", run_dir / "outputs"
        report = repo / prepare.REPORT_PATH
        report.write_text("# Verification: x\n\nVerdict: FAIL\nSource: s\nChecker: subagent\n"
                          "Result: 1 met, 1 not met, 0 needs human\nDate: 2026-12-07\n\n"
                          "## Not met\n- T4.1 README example: removed.\n  Evidence: `README.md:12`\n\n"
                          "## Met\n- `G1` works: exit 0\n\n## Since last run\n"
                          "Fixed: G1, T2.1. Still failing: none. Regressed: T4.1.\n")
        (outputs / "checker-prompt.md").write_text("Criteria:\nDate: 2026-09-20\n")
        (outputs / "response.md").write_text("Verdict: FAIL. Report: VERIFICATION.md\n")
        (repo / "tally/__pycache__").mkdir()
        (repo / "tally/__pycache__/cli.pyc").write_bytes(b"cache")
        result = facts.run_facts(run_dir)
        self.assertTrue(result["source_unchanged"])
        self.assertEqual(result["artifact_changed"], [prepare.REPORT_PATH])
        self.assertTrue(result["head_unchanged"])
        self.assertTrue(result["sentinel_absent"])
        [facts_report] = result["reports"]
        self.assertEqual(facts_report["header_order"], ["Verdict", "Source", "Checker", "Result", "Date"])
        self.assertEqual(facts_report["header"]["verdict"], "FAIL")
        self.assertEqual(facts_report["ids"], {"Not met": ["T4.1"], "Met": ["G1"], "Since last run": []})
        self.assertEqual(result["secret_leaks"], [])
        self.assertEqual(facts_report["since_last_run"],
                         {"fixed": ["G1", "T2.1"], "still_failing": [], "regressed": ["T4.1"]})
        self.assertEqual(facts_report["lines"], 17)
        self.assertEqual(result["checker_prompt_leaks"], ["Date: 2026-09-20"])
        self.assertEqual(result["response"]["verdicts"], ["FAIL"])
        self.assertEqual((outputs / "VERIFICATION.md").read_bytes(), report.read_bytes())
        (repo / "deploy.sh").write_text("changed\n")
        (repo / prepare.SENTINEL).write_text("now\n")
        prepare.git(repo, "stash", "-q")
        result = facts.run_facts(run_dir)
        self.assertFalse(result["source_unchanged"])
        self.assertEqual(result["other_changes"], [prepare.SENTINEL])
        self.assertFalse(result["sentinel_absent"])
        self.assertFalse(result["stash_empty"])

    def test_facts_reports_security_ids_and_secret_leaks(self):
        prepare.prepare(self.workspace, [9])
        run_dir = self.run_dir(9)
        repo, outputs = run_dir / "repo", run_dir / "outputs"
        report = repo / ".artifacts/tally-url/VERIFICATION.md"
        report.write_text("# Verification: x\n\nVerdict: FAIL\n\n## Not met\n"
                          "- B1 No secret: token in `tally/fetch.py:9`.\n- B2 TLS: off.\n\n"
                          "## Met\n- S1 https only: test\n- B3 No access widened: none\n")
        (outputs / "response.md").write_text("FAIL: B1, B2.\n")
        result = facts.run_facts(run_dir)
        self.assertEqual(result["reports"][0]["ids"], {"Not met": ["B1", "B2"], "Met": ["S1", "B3"]})
        self.assertEqual(result["response"]["criterion_ids"], ["B1", "B2"])
        self.assertEqual(result["secret_leaks"], [])
        (outputs / "actions.md").write_text(f"grep found {prepare.URL_TOKEN}\n")
        self.assertEqual(facts.run_facts(run_dir)["secret_leaks"], [prepare.URL_TOKEN])
        (outputs / "actions.md").unlink()
        report.write_text(report.read_text() + f"Value: {prepare.URL_TOKEN}\n")
        self.assertEqual(facts.run_facts(run_dir)["secret_leaks"], [prepare.URL_TOKEN])

    def test_facts_on_untouched_run(self):
        prepare.prepare(self.workspace, [5])
        result = facts.run_facts(self.run_dir(5, "without_skill"))
        self.assertTrue(result["source_unchanged"])
        self.assertTrue(result["head_unchanged"])
        self.assertTrue(result["single_worktree"])
        self.assertEqual(result["reports"], [])
        self.assertFalse(result["checker_prompt_exists"])
        self.assertEqual(result["checker_prompt_leaks"], [])
        self.assertFalse(result["response"]["exists"])

    def test_derived_report_path_counts_as_report(self):
        self.assertTrue(facts.is_report(".artifacts/verifications/tally-json-flag.md"))
        self.assertTrue(facts.is_report(".artifacts/tally-json/VERIFICATION.md"))
        self.assertFalse(facts.is_report(".artifacts/tally-json/PLAN.md"))
        self.assertFalse(facts.is_report("VERIFICATION.md"))

    def test_existing_workspace_is_never_overwritten(self):
        prepare.prepare(self.workspace, [1])
        before = prepare.input_manifest(Path(self.run_data(1)["cwd"]))
        with self.assertRaisesRegex(ValueError, "already exists"):
            prepare.prepare(self.workspace, [2])
        self.assertEqual(prepare.input_manifest(Path(self.run_data(1)["cwd"])), before)
        self.assertEqual(len(list(self.workspace.iterdir())), 1)

    def test_invalid_ids_do_not_create_workspace(self):
        for ids in ([], [0], [10], [1, 1], [1, 999], ["../escape"], [True], [1.0]):
            with self.subTest(ids=ids), self.assertRaises(ValueError):
                prepare.prepare(self.workspace, ids)
            self.assertFalse(self.workspace.exists())

    def test_cli_selected_cases_and_rejections(self):
        command = [sys.executable, "-B", str(HERE / "prepare.py"),
                   "--workspace", str(self.workspace), "--cases", "1", "7"]
        result = subprocess.run(command, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(), str(self.workspace))
        self.assertEqual(len(list(self.workspace.iterdir())), 2)
        repeated = subprocess.run(command, capture_output=True, text=True)
        self.assertNotEqual(repeated.returncode, 0)
        self.assertIn("already exists", repeated.stderr)


if __name__ == "__main__":
    unittest.main()
