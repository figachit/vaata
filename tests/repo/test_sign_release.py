import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

# Flatpak isn't in the CI image: only what decides who gets an update is tested here.
FAKE_TOOL = '''#!/bin/sh
echo "$(basename "$0") $*" >> "$TOOL_LOG"
case "$*" in "init --repo="*) mkdir "${2#--repo=}" ;; esac
'''


@unittest.skipUnless(shutil.which("gpg") and shutil.which("git"), "gpg and git are needed")
class SignReleaseTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.repo = Path(folder.name)
        for name in ("scripts", "packaging", "dist", "tools"):
            (self.repo / name).mkdir()
        shutil.copy(ROOT / "scripts/sign-release.sh", self.repo / "scripts")
        for name in ("flatpak", "ostree"):
            (self.repo / "tools" / name).write_text(FAKE_TOOL)
            (self.repo / "tools" / name).chmod(0o755)
        self.run_in_repo("git", "init", "-q")
        self.run_in_repo("git", "-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "--allow-empty", "-m", "x")
        self.private = self.new_key("one", self.repo / "packaging/updates.gpg")

    def run_in_repo(self, *args, **env):
        return subprocess.run(args, cwd=self.repo, capture_output=True, text=True, env={**os.environ, **env})

    def new_key(self, name, public):
        home = self.repo / name
        home.mkdir(mode=0o700)
        gpg = ("gpg", "--homedir", str(home), "--batch", "--quiet", "--passphrase", "")
        self.run_in_repo(*gpg, "--quick-gen-key", name, "ed25519", "sign", "never")
        self.run_in_repo(*gpg, "--output", str(public), "--export")
        key = self.run_in_repo(*gpg, "--armor", "--export-secret-keys").stdout
        self.run_in_repo("gpgconf", "--homedir", str(home), "--kill", "all")
        self.assertIn("PRIVATE KEY", key)
        return key

    def sign(self, version, key=None):
        (self.repo / f"dist/vaata-{version}-x86_64.flatpak").write_text("app")
        return self.run_in_repo("bash", "scripts/sign-release.sh", version, "site",
                                VAATA_SIGNING_KEY=self.private if key is None else key,
                                PATH=f"{self.repo / 'tools'}{os.pathsep}{os.environ['PATH']}",
                                TOOL_LOG=str(self.repo / "log"))

    def offered(self):
        file = self.repo / "site/flatpak/version"
        return file.read_text().strip() if file.exists() else None

    def test_alphas_are_offered_until_the_first_stable_release(self):
        self.run_in_repo("git", "tag", "v1.0.0-alpha.1")
        result = self.sign("1.0.0-alpha.2")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.offered(), "1.0.0-alpha.2")

    def test_later_alphas_are_downloads_only(self):
        self.run_in_repo("git", "tag", "v1.0.0")
        result = self.sign("1.1.0-alpha.1")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse((self.repo / "site").exists())
        self.assertIn("build-bundle", (self.repo / "log").read_text())

    def test_stable_releases_are_always_offered(self):
        self.run_in_repo("git", "tag", "v1.0.0")
        self.assertEqual(self.sign("1.1.0").returncode, 0)
        self.assertEqual(self.offered(), "1.1.0")

    def test_another_key_is_refused(self):
        # Installed copies trust the first key only: they could never update again.
        other = self.new_key("two", self.repo / "two.gpg")
        for key in (other, "", "not a key"):
            result = self.sign("1.0.0", key)
            self.assertNotEqual(result.returncode, 0)
            self.assertFalse((self.repo / "site").exists())
            self.assertFalse((self.repo / "log").exists())
