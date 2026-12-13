"""Exercise the workflow CLI in isolated repositories, without contacting GitHub."""

import os
from pathlib import Path
import plistlib
import subprocess
import sys
import tempfile
import unittest

from version import PROJECT


SCRIPT = Path(__file__).resolve().with_name("version.py")


class VersionTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.repo = self.root / "repo"
        self.repo.mkdir()
        self.env = {
            "PATH": os.environ["PATH"],
            "HOME": str(self.root),
            "GIT_CONFIG_NOSYSTEM": "1",
            "GIT_ALLOW_PROTOCOL": "file",
            "GITHUB_STEP_SUMMARY": str(self.root / "summary"),
        }
        self.git("init", "-b", "main")
        self.git("config", "user.name", "Version test")
        self.git("config", "user.email", "test@example.invalid")
        self.git("init", "--bare", "../remote.git")
        self.git("remote", "add", "origin", "../remote.git")
        (self.repo / PROJECT).parent.mkdir()
        self.project("0.0.1")
        self.commit()
        self.git("tag", "-a", "v0.0.1", "-m", "Prototype (build 1)")
        self.git("push", "origin", "main", "refs/tags/v0.0.1")
        self.git("switch", "-c", "test")
        self.commit()

    def git(self, *args):
        return subprocess.check_output(
            ["git", *args], cwd=self.repo, env=self.env, text=True,
            stderr=subprocess.PIPE).strip()

    def project(self, version):
        (self.repo / PROJECT).write_text(
            f"MARKETING_VERSION = {version};\nCURRENT_PROJECT_VERSION = 1;\n" * 2)

    def commit(self):
        self.git("add", ".")
        self.git("commit", "--allow-empty", "-m", "Change")

    def run_cli(self, command="publish", branch="test", error=None, **overrides):
        env = dict(self.env, GITHUB_EVENT_NAME="push", GITHUB_REF="refs/heads/" + branch,
                   GITHUB_SHA=self.git("rev-parse", "HEAD"))
        env.update(overrides)
        args = [sys.executable, "-B", str(SCRIPT), command]
        if command != "export":
            args.extend(["--branch", branch])
        result = subprocess.run(args, cwd=self.repo, env=env, capture_output=True, text=True)
        if error:
            self.assertNotEqual(result.returncode, 0)
            self.assertIn(error, result.stderr)
        else:
            self.assertEqual(result.returncode, 0, result.stderr)
        return result.stdout

    def check_config(self, tag, build, branch="test"):
        sha = self.git("rev-parse", "HEAD")
        expected = (f"// {tag} at {sha}\n"
                    f"MARKETING_VERSION = {tag[1:].split('-')[0]}\n"
                    f"CURRENT_PROJECT_VERSION = {build}\n")
        self.assertEqual(self.run_cli("preview", branch), expected)
        self.assertNotIn(tag, self.git("tag", "--list").splitlines())
        self.assertEqual(self.run_cli("publish", branch), expected)
        self.assertEqual(self.git("cat-file", "-t", tag), "tag")
        self.assertEqual(self.git("rev-parse", tag + "^{commit}"), sha)
        self.assertIn(sha + "\trefs/tags/" + tag + "^{}", self.git("ls-remote", "--tags", "origin"))
        refs = self.git("ls-remote", "origin")
        self.assertEqual(self.run_cli("publish", branch), expected)
        self.assertEqual(self.run_cli("export"), expected)
        self.assertEqual(self.git("ls-remote", "origin"), refs)
        self.assertEqual(self.git("status", "--porcelain"), "")

    def promote(self):
        self.git("push", "origin", "test")
        self.git("switch", "main")
        self.git("merge", "--no-ff", "test", "-m", "Promote test")

    def test_two_candidates_promotion_and_next_cycle(self):
        self.check_config("v0.0.2-rc.1", 2)
        self.commit()
        self.check_config("v0.0.2-rc.2", 3)
        self.promote()
        self.check_config("v0.0.2", 4, "main")
        self.git("switch", "test")
        self.commit()
        self.check_config("v0.0.3-rc.1", 5)
        self.promote()
        self.check_config("v0.0.3", 6, "main")

    def test_minor_series_and_numeric_order(self):
        self.project("0.10.0")
        self.commit()
        self.check_config("v0.10.0-rc.1", 2)
        self.commit()
        self.git("tag", "-a", "v0.10.0-rc.10", "-m", "ASLearner (build 11)")
        self.commit()
        self.check_config("v0.10.0-rc.11", 12)

    def test_write_guard_and_untagged_export(self):
        before = self.git("ls-remote", "origin")
        for override in [{"GITHUB_EVENT_NAME": "pull_request"},
                         {"GITHUB_REF": "refs/heads/topic"}, {"GITHUB_SHA": "wrong"}]:
            self.run_cli(error="matching protected branch push", **override)
        self.run_cli("export", error="no ASLearner version tag")
        self.assertEqual(self.git("ls-remote", "origin"), before)

    def test_missing_baseline_or_bad_metadata(self):
        self.git("tag", "-d", "v0.0.1")
        self.run_cli(error="Missing stable baseline")
        self.git("tag", "v0.0.1", "main")
        self.run_cli(error="Expected an annotated")

    def test_inconsistent_xcode_configurations(self):
        with (self.repo / PROJECT).open("a") as project:
            project.write("MARKETING_VERSION = 0.0.2;\n")
        self.run_cli(error="consistent numeric value")

    def test_retry_after_a_newer_merge(self):
        self.check_config("v0.0.2-rc.1", 2)
        first = self.git("rev-parse", "HEAD")
        self.commit()
        missed = self.git("rev-parse", "HEAD")
        self.commit()
        self.check_config("v0.0.2-rc.2", 3)
        before = self.git("ls-remote", "origin")
        self.git("switch", "--detach", missed)
        self.run_cli(error="predates or diverges")
        self.git("switch", "--detach", first)
        self.assertIn("v0.0.2-rc.1", self.run_cli())
        self.assertEqual(self.git("ls-remote", "origin"), before)

    def test_main_requires_a_tagged_second_parent(self):
        self.run_cli(branch="main", error="Use a merge commit")
        self.promote()
        self.run_cli(branch="main", error="newer tagged test candidate")

    def test_main_rejects_changed_tree(self):
        self.run_cli()
        self.promote()
        (self.repo / "unreviewed").write_text("change")
        self.git("add", ".")
        self.git("commit", "--amend", "--no-edit")
        self.run_cli(branch="main", error="changed the tested tree")

    def test_main_rejects_a_candidate_outside_test(self):
        self.run_cli()
        self.promote()
        self.git("update-ref", "refs/remotes/origin/test", "HEAD^1")
        self.run_cli(branch="main", error="must belong to the test branch")

    def xcode_keys(self):
        header = self.root / "ASLearnerVersion.h"
        subprocess.run(
            [sys.executable, "-B", str(SCRIPT.with_name("xcode_version.py"))],
            cwd=self.repo, env=dict(self.env, SCRIPT_OUTPUT_FILE_0=str(header)),
            check=True, capture_output=True)
        template = SCRIPT.parents[2] / "Config" / "ASLearner-Info.plist"
        data = subprocess.check_output(
            ["cc", "-E", "-P", "-x", "c", "-include", str(header), str(template)],
            cwd=self.repo, env=self.env)
        plist = plistlib.loads(data)
        return plist["CFBundleShortVersionString"], plist["CFBundleVersion"]

    def test_xcode_follows_late_tags_without_incrementing_the_build(self):
        self.assertEqual(self.xcode_keys(), ("0.0.1", "1"))
        self.run_cli()
        before = self.git("ls-remote", "origin")
        self.assertEqual(self.xcode_keys(), ("0.0.2", "2"))
        self.assertEqual(self.xcode_keys(), ("0.0.2", "2"))
        self.assertEqual(self.git("ls-remote", "origin"), before)
        self.assertEqual(self.git("status", "--porcelain"), "")

    def test_xcode_keeps_the_candidate_until_main_is_tagged(self):
        self.run_cli()
        self.commit()
        self.assertEqual(self.xcode_keys(), ("0.0.2", "2"))
        self.run_cli()
        self.promote()
        self.assertEqual(self.xcode_keys(), ("0.0.1", "1"))
        self.run_cli(branch="main")
        self.assertEqual(self.xcode_keys(), ("0.0.2", "4"))
        self.git("switch", "test")
        self.assertEqual(self.xcode_keys(), ("0.0.2", "3"))

    def test_xcode_falls_back_to_build_settings_without_tags(self):
        self.git("tag", "-d", "v0.0.1")
        self.assertEqual(self.xcode_keys(), ("$(MARKETING_VERSION)", "$(CURRENT_PROJECT_VERSION)"))


if __name__ == "__main__":
    unittest.main()
