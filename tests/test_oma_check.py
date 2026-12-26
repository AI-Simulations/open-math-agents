"""Test oma.sh check with a local stub. No Lean or network is needed."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]


class CheckVerdictTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        (self.root / "tools").mkdir()
        shutil.copy2(ROOT / "tools/oma.sh", self.root / "tools/oma.sh")
        checker = self.root / "stubcheck"
        checker.write_text(r'''#!/usr/bin/env bash
case "$1" in
  proofs/aborted.lean) exit 2 ;;
  proofs/malformed.lean)
    printf '%s\n' '{"verdict":"accepted","reason":"ok","file":"proofs/malformed.lean","prerequisite":"\nstatements/needed.lean"}' > "$2"
    exit 0 ;;
  proofs/unknown.lean)
    printf '%s\n' '{"verdict":"ACCEPTED","reason":"ok","file":"proofs/unknown.lean"}' > "$2"
    exit 0 ;;
  proofs/dependent.lean)
    printf '%s\n' '{"verdict":"accepted","reason":"ok","file":"proofs/dependent.lean","prerequisite":"statements/needed.lean"}' > "$2"
    exit 0 ;;
  proofs/rejected.lean)
    printf '%s\n' '{"verdict":"rejected","reason":"stub rejected","log":"rejection log"}' > "$2"
    exit 1 ;;
esac
file="$1"
[[ "$file" != proofs/wrong-file.lean ]] || file=proofs/other.lean
printf '{"verdict":"accepted","reason":"stub accepted","log":"","file":"%s"}\n' "$file" > "$2"
[[ "$1" != proofs/failed.lean ]] || exit 2
if [[ "$1" == proofs/overlapping.lean ]]; then
  # The second invocation finishes before the first checker returns.
  bash tools/oma.sh check rejected > nested.out 2>&1
  test "$?" -eq 1
fi
''')
        checker.chmod(0o755)
        self.env = dict(os.environ, OMA_CHECK=str(checker))

    def check(self, problem):
        return subprocess.run(
            ["bash", "tools/oma.sh", "check", problem], cwd=self.root, env=self.env,
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=10,
        )

    def test_checker_exit_without_a_verdict(self):
        first = self.check("accepted")
        self.assertEqual(first.returncode, 0, first.stdout)
        failed = self.check("aborted")
        self.assertNotEqual(failed.returncode, 0, failed.stdout)
        self.assertIn("checker produced no verdict for aborted", failed.stdout)
        self.assertNotIn("ACCEPTED", failed.stdout)

    def test_accepted_verdict_does_not_override_checker_failure(self):
        failed = self.check("failed")
        self.assertNotEqual(failed.returncode, 0, failed.stdout)
        self.assertIn("checker exited with status 2", failed.stdout)
        self.assertNotIn("ACCEPTED", failed.stdout)

    def test_accepted_verdict_must_match_the_checked_file(self):
        failed = self.check("wrong-file")
        self.assertNotEqual(failed.returncode, 0, failed.stdout)
        self.assertIn("checker verdict is not for proofs/wrong-file.lean", failed.stdout)
        self.assertNotIn("ACCEPTED", failed.stdout)

    def test_malformed_verdict_cannot_look_accepted_or_drop_a_dependency(self):
        for problem in ("malformed", "unknown"):
            with self.subTest(problem=problem):
                result = self.check(problem)
                self.assertNotEqual(result.returncode, 0, result.stdout)
                self.assertNotIn("ACCEPTED", result.stdout)

    def test_verdict_destination_is_a_directory(self):
        target = self.root / ".oma/verdict.json"
        target.mkdir(parents=True)
        result = self.check("accepted")
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertNotIn("ACCEPTED", result.stdout)
        self.assertEqual(list(target.iterdir()), [])
        self.assertEqual(list(target.parent.glob("verdict.*")), [target])

    def test_submit_keeps_its_prerequisite_after_another_check(self):
        # The second hash is read after the checker returns, just before preflight.
        git = self.root / "git"
        git.write_text(r'''#!/bin/sh
if [ "$1" = hash-object ]; then
  if [ -f first ]; then bash tools/oma.sh check accepted >/dev/null || exit 1; fi
  touch first
  echo abc
fi
''')
        gh = self.root / "gh"
        gh.write_text(r'''#!/bin/sh
case "$*" in
  *parent=refs/heads/main:statements/needed.lean*) printf '\nwait\n' ;;
  *) exit 1 ;;
esac
''')
        git.chmod(0o755)
        gh.chmod(0o755)
        result = subprocess.run(
            ["bash", "tools/oma.sh", "submit", "dependent"], cwd=self.root,
            env=dict(self.env, PATH=str(self.root) + os.pathsep + self.env["PATH"]),
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=10,
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Wait for statements/needed.lean", result.stdout)
        saved = json.loads((self.root / ".oma/verdict.json").read_text())
        self.assertEqual(saved["file"], "proofs/accepted.lean")

    def test_overlapping_checks_read_their_own_verdicts(self):
        first = self.check("overlapping")
        self.assertEqual(first.returncode, 0, first.stdout)
        self.assertIn("ACCEPTED: stub accepted", first.stdout)
        self.assertEqual((self.root / "nested.out").read_text(),
                         "REJECTED: stub rejected\nrejection log\n")
        saved = json.loads((self.root / ".oma/verdict.json").read_text())
        self.assertEqual(saved["verdict"], "accepted")


if __name__ == "__main__":
    unittest.main()
