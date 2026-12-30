"""Synthetic offline regression suite for disabled release qualification; no keys, network or publication."""
import unittest
from release_intent_guard import context, qualify, OWNER, REPO_ID, REPO

def fixtures():
    sha = "a" * 40
    manifest = {"latest_version":"1.0.46+49", "sha256":"b"*64}
    intent = {"enabled":True, "source_sha":sha, "expected_live_version":manifest["latest_version"],
              "expected_live_sha256":manifest["sha256"], "candidate":"1.0.46+50"}
    ctx = {"repo":REPO, "repo_id":REPO_ID, "owner":OWNER, "actor":OWNER,
           "trigger_actor":OWNER, "branch":"refs/heads/main", "protected":True, "attempt":1,
           "env_owner":OWNER, "env_main_only":True, "env_admin_bypass":False,
           "source_sha":sha, "sha":sha, "qa_sha":sha, "qa_result":"success"}
    return intent, ctx, manifest

class GuardTests(unittest.TestCase):
    def test_valid_context(self):
        intent, ctx, manifest = fixtures()
        self.assertTrue(qualify(intent, ctx, manifest))

    def test_context_type_confusion(self):
        _, ctx, _ = fixtures()
        for key in ("repo_id", "owner", "actor", "trigger_actor", "attempt", "env_owner"):
            for value in (float(ctx[key]), True, None, str(ctx[key])):
                with self.subTest(key=key, value=value):
                    changed = dict(ctx, **{key:value})
                    with self.assertRaisesRegex(ValueError, "noninteger context identity/attempt"):
                        context(changed)
            with self.subTest(key=key, missing=True):
                changed = dict(ctx)
                del changed[key]
                with self.assertRaisesRegex(ValueError, "noninteger context identity/attempt"):
                    context(changed)

    def test_untrusted_context(self):
        _, ctx, _ = fixtures()
        for change in ({"attempt":2},{"qa_sha":"c"*40},{"protected":False},{"env_admin_bypass":True}):
            with self.subTest(change=change), self.assertRaises(ValueError):
                context(dict(ctx, **change))

    def test_invalid_release_intent(self):
        intent, ctx, manifest = fixtures()
        for change in ({"enabled":False},{"candidate":"1.0.46+49"},{"candidate":"1.0.45+50"},
                       {"candidate":"1.0.46+0"},{"expected_live_sha256":"c"*64}):
            with self.subTest(change=change), self.assertRaises(ValueError):
                qualify(dict(intent, **change), ctx, manifest)

if __name__ == "__main__":
    unittest.main()
