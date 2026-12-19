#!/usr/bin/env python3
"""Check credential transport with a fake Helm; never contact a cluster."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import tarfile
import tempfile
import unittest


CHART = Path(__file__).resolve().parents[1]
PASSWORD = "test-only: spaces,comma={braces}\\slash\nsecond-line"
FAKE_HELM = '''#!/usr/bin/env python3
import json
import os
from pathlib import Path
import sys

args = sys.argv[1:]
log = Path(os.environ["HELM_TEST_LOG"])
if args[0] == "status":
    log.write_text("status called")
    sys.exit(int(os.environ["HELM_TEST_STATUS"]))
password_file = Path(args[args.index("--set-file") + 1].split("=", 1)[1])
log.write_text(json.dumps({
    "args": args,
    "password_file": str(password_file),
    "private": password_file.stat().st_mode & 0o777 == 0o600,
    "exact": password_file.read_bytes() == os.environ["HELM_TEST_PASSWORD"].encode(),
    "environment_cleared": "SQUID_PROXY_PASSWORD" not in os.environ,
}))
sys.exit(int(os.environ["HELM_TEST_EXIT"]))
'''


class CredentialChecks(unittest.TestCase):
    def run_install(self, password, status=1, exit_code=0, local=False):
        with tempfile.TemporaryDirectory(prefix="squid credentials ") as directory:
            root = Path(directory)
            chart = root / "chart"
            chart.mkdir()
            for name in ("install.sh", "values.yaml", "values.local.yaml.example"):
                shutil.copy2(CHART / name, chart / name)
            if local:
                shutil.copy2(chart / "values.local.yaml.example", chart / "values.local.yaml")
            binary = root / "bin"
            binary.mkdir()
            helm = binary / "helm"
            helm.write_text(FAKE_HELM)
            helm.chmod(0o755)
            log = root / "helm.json"
            env = dict(os.environ, PATH=f"{binary}:{os.environ['PATH']}", TMPDIR=str(root),
                       HELM_TEST_LOG=str(log), HELM_TEST_STATUS=str(status),
                       HELM_TEST_EXIT=str(exit_code), HELM_TEST_PASSWORD=PASSWORD)
            env.pop("SQUID_PROXY_PASSWORD", None)
            if password is not None:
                env["SQUID_PROXY_PASSWORD"] = password
            result = subprocess.run(["bash", "-x", str(chart / "install.sh")],
                                    cwd=root, env=env, capture_output=True, text=True)
            self.assertNotIn(PASSWORD, result.stdout + result.stderr)
            self.assertEqual(list(root.glob("squid-password.*")), [], "password file survived")
            if password:
                self.assertEqual(result.returncode, exit_code)
                record = json.loads(log.read_text())
                self.assertTrue(record["private"], "password file was not private")
                self.assertTrue(record["exact"], "password bytes changed")
                self.assertTrue(record["environment_cleared"])
                self.assertFalse(Path(record["password_file"]).exists())
                self.assertNotIn(PASSWORD, json.dumps(record["args"]))
                self.assertEqual(record["args"][0], "upgrade" if status == 0 else "install")
                self.assertIn("./values.local.yaml" if local else "./values.local.yaml.example",
                              record["args"])
            else:
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("Set SQUID_PROXY_PASSWORD", result.stderr)
                self.assertFalse(log.exists(), "Helm ran without a password")

    def test_missing_or_empty_password_fails_before_helm(self):
        for password in (None, ""):
            with self.subTest(password=password):
                self.run_install(password)

    def test_install_and_upgrade_preserve_password_without_logging(self):
        for status in (0, 1):
            for local in (False, True):
                with self.subTest(status=status, local=local):
                    self.run_install(PASSWORD, status=status, local=local)

    def test_helm_failure_removes_password_file(self):
        for status in (0, 1):
            with self.subTest(status=status):
                self.run_install(PASSWORD, status=status, exit_code=17)

    def test_package_excludes_private_values_and_stale_outputs(self):
        with tempfile.TemporaryDirectory(prefix="squid package ") as directory:
            root = Path(directory)
            chart = root / "chart"
            shutil.copytree(CHART, chart)
            (chart / "values.local.yaml").write_text("private-test-marker: never-package\n")
            (chart / "drunk-squid-basic-auth-proxy-0.0.0.tgz").write_bytes(b"stale output")
            (chart / "index.yaml").write_text("stale index\n")
            subprocess.run(["helm", "package", str(chart), "--destination", str(root)],
                           check=True, capture_output=True)
            with tarfile.open(next(root.glob("*.tgz"))) as archive:
                names = archive.getnames()
                self.assertFalse(any(Path(name).name == "values.local.yaml" for name in names))
                self.assertFalse(any(Path(name).name == "index.yaml" for name in names))
                self.assertFalse(any(name.endswith(".tgz") for name in names))
                self.assertTrue(any("charts/drunk-app/Chart.yaml" in name for name in names))
                self.assertTrue(any("charts/ingress-nginx/Chart.yaml" in name for name in names))


if __name__ == "__main__":
    unittest.main()
