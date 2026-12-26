"""Guards on repository configuration that GitHub would otherwise only check late."""
import json
import re
import shutil
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
WORKFLOWS = ROOT / ".github" / "workflows"


def node(script):
    """Run script with the release config loaded as `cfg` and return its JSON output."""
    result = subprocess.run([shutil.which("node"), "-e", 'const cfg = require("./release.config.cjs");' + script],
                            cwd=ROOT, capture_output=True, text=True, check=True)
    return json.loads(result.stdout)


class RepoConfigTest(unittest.TestCase):
    def test_no_privileged_triggers(self):
        files = list(WORKFLOWS.glob("*.yml"))
        self.assertGreaterEqual(len(files), 4)
        for f in files:
            self.assertNotRegex(f.read_text(), r"pull_request_target|issue_comment|workflow_run", f.name)

    def test_release_tools_are_locked(self):
        # The release jobs can write to the repository: they run exactly what the lock file names, never the newest.
        text = (WORKFLOWS / "release.yml").read_text(encoding="utf-8")
        self.assertNotRegex(text, r"\bnpx\b|npm (install|i)\b")
        self.assertEqual(text.count("npm ci --ignore-scripts --prefix .github/release"), 2)
        wanted = json.loads((ROOT / ".github/release/package.json").read_text())["dependencies"]
        locked = json.loads((ROOT / ".github/release/package-lock.json").read_text())["packages"]
        self.assertEqual(locked[""]["dependencies"], wanted)
        # Preset 10 needs a newer changelog writer than semantic-release 25 ships.
        self.assertEqual({name: locked[f"node_modules/{name}"]["version"].split(".")[0] for name in wanted},
                         {"@semantic-release/exec": "7", "conventional-changelog-conventionalcommits": "9",
                          "semantic-release": "25"})
        for name, package in locked.items():
            if name and not package.get("inBundle"):
                self.assertIn("integrity", package, name)

    def test_actions_are_pinned_to_commits(self):
        # A tag can be moved to other code later. Dependabot raises the commit and the version behind it.
        for f in [*WORKFLOWS.glob("*.yml"), *(ROOT / ".github/actions").glob("*/action.yml")]:
            for action in re.findall(r"uses: +(?!\./)(.+)", f.read_text(encoding="utf-8")):
                self.assertRegex(action, r"^[\w./-]+@[0-9a-f]{40} # v\d+\.\d+\.\d+$", f.name)

    def test_os_list_is_a_repo_variable(self):
        # The app is Linux only: Ubuntu by default, more with the FULL_TEST_OS variable.
        expr = """os: ${{ fromJSON(vars.FULL_TEST_OS || '["ubuntu-latest"]') }}"""
        self.assertIn(expr, (WORKFLOWS / "full-tests.yml").read_text(encoding="utf-8"))

    def test_every_job_has_a_timeout(self):
        for f in WORKFLOWS.glob("*.yml"):
            text = f.read_text(encoding="utf-8")
            jobs = re.findall(r"(?m)^  ([a-z_-]+):", text.split("\njobs:", 1)[1])
            calls = len(re.findall(r"(?m)^    uses: ", text))   # a reusable workflow call has its own timeouts
            self.assertEqual(text.count("timeout-minutes:"), len(jobs) - calls, f.name)

    def test_matrix_has_one_summary_check(self):
        text = (WORKFLOWS / "full-tests.yml").read_text(encoding="utf-8")
        self.assertRegex(text, r"(?s)full-tests-result:[^\n]*\s+needs: full-tests\s+if: always\(\)")

    def test_title_pattern(self):
        self.assertIn("subjectPattern: ^(?![A-Z]).+$", (WORKFLOWS / "pr.yml").read_text(encoding="utf-8"))

    @unittest.skipUnless(shutil.which("node"), "node is needed to load the release config")
    def test_release_branches(self):
        branches = node("console.log(JSON.stringify(cfg.branches))")
        self.assertEqual(branches, ["main", {"name": "next", "prerelease": "alpha"}])

    @unittest.skipUnless(shutil.which("node"), "node is needed to load the release config")
    def test_only_an_uppercase_footer_with_colon_is_breaking(self):
        lines = ["BREAKING CHANGE: renamed", "BREAKING-CHANGE: renamed", "BREAKING CHANGE:",
                 "breaking change (scenario 10).", "breaking change: no", "BREAKING CHANGE without colon",
                 "  BREAKING CHANGE: indented", "* BREAKING CHANGE: listed"]
        matched = node(f"""
            const plugins = cfg.plugins.filter(p => /commit-analyzer|release-notes/.test(p[0]));
            console.log(JSON.stringify(plugins.map(([, options]) => {{
              const pattern = options.parserOpts.notesPattern("BREAKING CHANGE|BREAKING-CHANGE");
              return {json.dumps(lines)}.filter(line => pattern.test(line));
            }})))""")
        self.assertEqual(matched, [lines[:3], lines[:3]])

    def test_shell_scripts_keep_lf_on_windows(self):
        self.assertIn("*.sh text eol=lf", (ROOT / ".gitattributes").read_text())

    def test_claude_md_only_imports_agents(self):
        self.assertEqual((ROOT / "CLAUDE.md").read_text().strip(), "@AGENTS.md")

    def test_pr_template_cannot_trigger_major(self):
        text = (ROOT / ".github/pull_request_template.md").read_text()
        self.assertNotRegex(text, r"(?m)^\s*BREAKING[ -]CHANGE")

    def test_flatpak_sources_are_pinned_to_commits(self):
        # A tag can be moved to other code later; with a commit too, flatpak-builder refuses it.
        sources = (ROOT / "io.github.figachit.Vaata.yml").read_text().split("- type: git\n")[1:]
        self.assertTrue(sources)
        for source in sources:
            self.assertRegex(source, r"\A +url: \S+\n +tag: \S+\n +commit: [0-9a-f]{40}\n")
