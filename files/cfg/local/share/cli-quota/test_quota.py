"""Plan limit parsing and failure isolation, with no network access."""
import hashlib
import json
import os
import stat
import sys
import tempfile
import time
import unittest
import urllib.error
from pathlib import Path

import quota
from quota_cache import ReadError, UsageCache

CLAUDE = {"five_hour": {"utilization": 0.0, "resets_at": None},
    "seven_day": {"utilization": 100.0, "resets_at": "2026-10-03T07:59:59+00:00"},
    "seven_day_opus": None,
    "limits": [
        {"kind": "session", "percent": 0, "resets_at": None, "scope": None},
        {"kind": "weekly_all", "percent": 100, "resets_at": "2026-10-03T07:59:59+00:00", "scope": None}]}
CODEX = {"plan_type": "plus", "rate_limit": {
    "primary_window": {"used_percent": 17, "limit_window_seconds": 18000, "reset_at": 1790975387},
    "secondary_window": {"used_percent": 85, "limit_window_seconds": 604800, "reset_at": 1791285713}}}
ORG = "11111111-2222-3333-4444-555555555555"
GRANT = {"id": "launch-reset", "label": "Launch reset", "resets_total": 1, "resets_left": 1,
    "starts_at": "2020-01-01T00:00:00+00:00", "ends_at": "2999-01-01T00:00:00+00:00", "paused": False}


def claude_usage(*grants, eligible=True):
    return {**CLAUDE, "cedar_ember": {"eligible": eligible, "grants": list(grants)}}


def auth_dir(*accounts):
    temp = tempfile.TemporaryDirectory()
    for index, account in enumerate(accounts):
        Path(temp.name, f"{index}.json").write_text(json.dumps(account))
    return temp


class Quota(unittest.TestCase):
    def test_cached_usage_keeps_the_last_windows_and_reports_the_cooldown(self):
        temp = auth_dir({'type': 'claude', 'email': 'a@example.com', 'access_token': 't', 'priority': 20})
        self.addCleanup(temp.cleanup)
        now = [0]
        cache = UsageCache(lambda: now[0])
        first = quota.collect_quota(temp.name, lambda *args: CLAUDE, cache)['accounts'][0]
        now[0] = 300

        def fetch(*args):
            raise urllib.error.HTTPError('https://provider.invalid/usage', 429, 'limited', {'Retry-After': '900'}, None)

        with self.assertLogs('quota_cache', level='WARNING'):
            account = quota.collect_quota(temp.name, fetch, cache)['accounts'][0]
        self.assertEqual(account['windows'], first['windows'])
        self.assertEqual(account['updated_at'], first['updated_at'])
        self.assertEqual(account['priority'], 20)
        self.assertTrue(account['retry_at'])
        self.assertIn('Rate limited.', account['error'])
        self.assertIn('out of date', account['error'])

    def test_provider_availability_survives_the_shared_api(self):
        codex = {**CODEX, 'rate_limit': {**CODEX['rate_limit'], 'allowed': False}}
        account = quota.read_account({'type': 'codex', 'access_token': 't'}, lambda *args: codex)
        self.assertFalse(account['available'])
        claude = {**CLAUDE, 'five_hour': {**CLAUDE['five_hour'], 'locked_reason': 'blocked'}}
        account = quota.read_account({'type': 'claude', 'access_token': 't'}, lambda *args: claude)
        self.assertFalse(account['available'])

    def test_priority_is_the_stored_integer_even_when_sign_in_expires(self):
        for priority, expected in ((20, 20), (0, 0), (-10, -10), (None, None), ("20", None), (True, None)):
            with self.subTest(priority=priority):
                account = quota.read_account({"type": "codex", "priority": priority}, None)
                self.assertEqual(account["priority"], expected)
                self.assertEqual(account["error"], quota.EXPIRED)

    def test_claude_session_and_weekly_limits_keep_idle_reset_empty(self):
        windows = quota.claude_windows(CLAUDE)
        self.assertEqual([item["label"] for item in windows], ["5 hours", "Weekly"])
        self.assertEqual(windows[0]["resets_at"], None)
        self.assertEqual(windows[1]["percent"], 100.0)

    def test_claude_limits_are_authoritative_and_skip_model_scoped_and_unknown_kinds(self):
        payload = {**CLAUDE, "limits": [
            {"kind": "weekly_scoped", "percent": 20, "resets_at": "2026-11-22T08:00:00+00:00",
                "scope": {"model": {"id": None, "display_name": "Fable"}, "surface": None}},
            {"kind": "future_limit", "percent": 20}]}

        self.assertEqual(quota.claude_windows(payload), [])

    def test_codex_windows_are_labelled_by_length(self):
        windows = quota.codex_windows(CODEX)
        self.assertEqual([(item["label"], item["percent"]) for item in windows],
            [("5 hours", 17.0), ("Weekly", 85.0)])
        self.assertTrue(windows[0]["resets_at"].startswith("2026-10-"))

    def test_one_failing_account_does_not_hide_the_others(self):
        temp = auth_dir(
            {"type": "claude", "email": "a@example.com", "access_token": "dead"},
            {"type": "claude", "email": "b@example.com", "access_token": "live"},
            {"type": "claude", "email": "off@example.com", "access_token": "x", "disabled": True},
            {"type": "other", "access_token": "x"})
        self.addCleanup(temp.cleanup)

        def fetch(url, headers):
            if headers["Authorization"] == "Bearer dead":
                raise urllib.error.HTTPError(url, 401, "no", {}, None)
            return CLAUDE

        accounts = quota.collect_quota(temp.name, fetch)["accounts"]
        self.assertEqual([item["name"] for item in accounts], ["a@example.com", "b@example.com"])
        self.assertEqual(accounts[0]["error"], quota.EXPIRED)
        self.assertEqual(accounts[0]["windows"], [])
        self.assertEqual(accounts[1]["error"], "")
        self.assertEqual(len(accounts[1]["windows"]), 2)

    def test_network_failure_is_reported_without_raising(self):
        temp = auth_dir({"type": "codex", "email": "c@example.com", "access_token": "t", "account_id": "1"})
        self.addCleanup(temp.cleanup)

        def fetch(url, headers):
            raise OSError("offline")

        account = quota.collect_quota(temp.name, fetch)["accounts"][0]
        self.assertEqual(account["error"], "Provider unreachable.")

    def test_codex_request_carries_the_account_id(self):
        temp = auth_dir({"type": "codex", "email": "c@example.com", "access_token": "t", "account_id": "acct"})
        self.addCleanup(temp.cleanup)
        seen = {}

        def fetch(url, headers):
            seen.update(headers)
            return CODEX

        account = quota.collect_quota(temp.name, fetch)["accounts"][0]
        self.assertEqual(seen["chatgpt-account-id"], "acct")
        self.assertEqual(account["plan"], "plus")


class ClaudeResets(unittest.TestCase):
    """Every provider call is a fake: nothing here can spend a real reset."""

    def account(self, **extra):
        temp = auth_dir({"type": "claude", "email": "a@example.com", "access_token": "t",
            "organization_uuid": ORG, **extra})
        self.addCleanup(temp.cleanup)
        return temp

    def test_usable_grants_count_as_available_resets(self):
        paused = {**GRANT, "id": "paused", "paused": True}
        spent = {**GRANT, "id": "spent", "resets_left": 0}
        expired = {**GRANT, "id": "expired", "ends_at": "2020-02-01T00:00:00+00:00"}
        two = {**GRANT, "id": "two", "resets_left": 2, "ends_at": "2998-01-01T00:00:00+00:00"}
        fable = {**GRANT, "id": "launch-2610-fable-week", "ends_at": "2997-01-01T00:00:00+00:00",
            "label": "New model launch: one Fable reset for Pro and Team Standard, launch week only"}
        usage = claude_usage(GRANT, paused, spent, expired, two, fable)
        temp = self.account()

        account = quota.collect_quota(temp.name, lambda url, headers: usage)["accounts"][0]
        self.assertEqual(account["resets"], {"available": 3})

        listing = quota.list_resets("0", temp.name, lambda url, headers: usage)
        self.assertEqual([item["id"] for item in listing["credits"]], ["two", "launch-reset"])
        self.assertEqual(listing["credits"][1]["title"], "Launch reset")

    def test_accounts_without_an_offer_show_no_resets(self):
        temp = self.account()
        fable = {**GRANT, "label": "New model launch: one Fable reset"}

        for payload in (CLAUDE, claude_usage(GRANT, eligible=False), claude_usage(), claude_usage(fable)):
            account = quota.collect_quota(temp.name, lambda url, headers: payload)["accounts"][0]
            self.assertNotIn("resets", account)

    def test_reset_posts_the_grant_to_the_accounts_organization(self):
        temp = self.account()
        sent = {}

        def post(url, headers, body):
            sent.update(url=url, headers=headers, body=body)
            return {"result": "reset"}

        self.assertEqual(quota.reset_credit("0", None, temp.name, lambda url, headers: claude_usage(GRANT), post), {"ok": True})
        self.assertEqual(sent["url"], f"{quota.CLAUDE_BASE}/organizations/{ORG}/reset_rate_limits")
        self.assertEqual(sent["body"]["program"], "cedar_ember")
        self.assertEqual(sent["body"]["grant_id"], "launch-reset")
        self.assertEqual(sent["headers"]["Authorization"], "Bearer t")
        self.assertTrue(sent["headers"]["User-Agent"].startswith("claude-cli/"))

    def test_refusals_are_reported_and_a_stale_grant_is_never_sent(self):
        temp = self.account()
        calls = []

        def post(url, headers, body):
            calls.append(body)
            return {"result": "not_limited"}

        fetch = lambda url, headers: claude_usage(GRANT)
        with self.assertRaises(quota.ResetError) as refused:
            quota.reset_credit("0", "launch-reset", temp.name, fetch, post)
        self.assertEqual(str(refused.exception), quota.RESET_MESSAGES["not_limited"])
        with self.assertRaises(quota.ResetError):
            quota.reset_credit("0", "someone-elses", temp.name, fetch, post)
        with self.assertRaises(quota.ResetError):
            quota.reset_credit("0", None, temp.name, lambda url, headers: claude_usage(), post)
        self.assertEqual(len(calls), 1)

    def test_missing_organization_is_refused_before_anything_is_sent(self):
        temp = self.account(organization_uuid="not-a-uuid")

        def post(url, headers, body):
            raise AssertionError("must not be sent")

        with self.assertRaises(quota.ResetError):
            quota.reset_credit("0", None, temp.name, lambda url, headers: claude_usage(GRANT), post)


AGY_USAGE = {"groups": [
    {"name": "Gemini Models", "buckets": [
        {"id": "gemini-weekly", "window": "weekly", "remaining_fraction": 0.25, "reset_time": "2026-12-03T10:15:44Z"},
        {"id": "gemini-5h", "window": "5h", "reset_time": "2026-12-01T09:38:41Z"}]},
    {"name": "Claude and GPT models", "buckets": [
        {"id": "3p-5h", "window": "5h", "remaining_fraction": 1, "reset_time": "1970-01-01T00:00:00Z"}]}]}


class Antigravity(unittest.TestCase):
    def folder(self, signed_in=True):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        folder = Path(temp.name)

        if signed_in:
            (folder / "antigravity-acp").mkdir()
            (folder / "antigravity-acp" / "antigravity-oauth-token").write_text("{}")

        return folder

    def fake_agy(self, body):
        """An agy stand-in that records its arguments and environment, then runs `body`."""
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        script = Path(temp.name, "agy")
        record = Path(temp.name, "call.json")
        script.write_text(f"#!{sys.executable}\nimport json, os, sys, time\n"
            f"open({str(record)!r}, 'w').write(json.dumps({{'argv': sys.argv[1:], 'ssh': os.environ.get('SSH_CONNECTION')}}))\n"
            f"{body}\n")
        script.chmod(script.stat().st_mode | stat.S_IEXEC)

        return str(script), record, Path(temp.name)

    def test_instances_are_t3_antigravity_entries_with_hashed_folders(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        settings = Path(temp.name, "settings.json")
        settings.write_text(json.dumps({"providerInstances": {
            "antigravity_zotty": {"driver": "antigravity", "displayName": "Antigravity Zotty", "enabled": True},
            "antigravity_off": {"driver": "antigravity", "displayName": "Off", "enabled": False},
            "codex": {"driver": "codex", "displayName": "Codex"},
            "antigravity": {"driver": "antigravity"}}}))

        instances = quota.antigravity_instances(settings, Path("/root"))

        self.assertEqual([(item.id, item.name) for item in instances],
            [("antigravity", "antigravity"), ("antigravity_zotty", "Antigravity Zotty")])
        self.assertEqual(instances[1].folder, Path("/root", hashlib.sha256(b"antigravity_zotty").hexdigest()))
        self.assertEqual(quota.antigravity_instances(Path(temp.name, "missing.json")), [])

    def test_windows_show_gemini_five_hours_first_and_a_missing_fraction_is_used_up(self):
        windows = quota.antigravity_windows(AGY_USAGE)

        self.assertEqual([(item["label"], item["percent"], item["resets_at"]) for item in windows],
            [("Gemini 5h", 100.0, "2026-12-01T09:38:41Z"), ("Gemini 7d", 75.0, "2026-12-03T10:15:44Z")])

    def test_an_unused_bucket_has_no_reset_and_unknown_shapes_are_errors(self):
        unused = {"groups": [{"buckets": [{"id": "gemini-5h", "remaining_fraction": 1, "reset_time": "1970-01-01T00:00:00Z"}]}]}

        self.assertEqual(quota.antigravity_windows(unused)[0]["resets_at"], None)

        for usage in ({"groups": []}, {"groups": [{"buckets": [{"id": "gemini-5h", "remaining_fraction": "x"}]}]}):
            with self.assertRaises(ReadError):
                quota.antigravity_windows(usage)

    def test_each_instance_is_read_once_per_poll_with_its_own_name(self):
        folder = self.folder()
        instance = quota.AntigravityInstance("antigravity_zotty", "Antigravity Zotty", folder)
        calls = []

        def run_usage(item):
            calls.append(item)

            return quota.AgyUsage(AGY_USAGE, "zotty@example.com")

        cache = UsageCache(lambda: 0)

        for _ in range(2):
            account = quota.collect_quota(folder, lambda *args: {}, cache, [instance], run_usage)["accounts"][0]

        self.assertEqual(calls, [instance])
        self.assertEqual((account["id"], account["provider"], account["name"], account["email"], account["error"]),
            ("t3-antigravity_zotty", "antigravity", "Antigravity Zotty", "zotty@example.com", ""))
        self.assertEqual([item["label"] for item in account["windows"]], ["Gemini 5h", "Gemini 7d"])

    def test_an_instance_without_a_login_never_starts_agy(self):
        instance = quota.AntigravityInstance("antigravity", "Antigravity Tiso", self.folder(signed_in=False))

        def run_usage(item):
            raise AssertionError("agy must not start")

        account = quota.collect_quota(Path("/nonexistent"), lambda *args: {}, None, [instance], run_usage)["accounts"][0]

        self.assertEqual((account["error"], account["email"]), (quota.ANTIGRAVITY_SIGN_IN, None))

    def test_a_failed_read_shows_its_own_message(self):
        instance = quota.AntigravityInstance("antigravity", "Antigravity Tiso", self.folder())

        def run_usage(item):
            raise ReadError("agy did not answer within 30 seconds. Check this instance's sign-in in T3.")

        account = quota.collect_quota(Path("/nonexistent"), lambda *args: {}, None, [instance], run_usage)["accounts"][0]

        self.assertEqual(account["error"], "agy did not answer within 30 seconds. Check this instance's sign-in in T3.")
        self.assertEqual(account["windows"], [])

    def test_agy_runs_headless_on_the_instance_folder_without_the_keyring(self):
        reply = {"status": "SUCCESS", "command": {"name": "usage", "data": AGY_USAGE}}
        log = ("I1210 10:25:51.355415 1 server_oauth.go:251] applyAuthResult: email=zotty@example.com\n"
            "I1210 10:25:51.355422 1 server_oauth.go:258] OAuth: authenticated successfully as zotty@example.com\n")
        agy, record, state = self.fake_agy(f"open(sys.argv[-1], 'w').write({log!r})\n"
            f"print({json.dumps(json.dumps(reply))})")
        instance = quota.AntigravityInstance("antigravity_zotty", "Antigravity Zotty", Path("/t3/zotty"))

        usage = quota.run_agy_usage(instance, agy, 10, state)

        call = json.loads(record.read_text())
        self.assertEqual(usage, quota.AgyUsage(AGY_USAGE, "zotty@example.com"))
        self.assertEqual(call["argv"], ["--gemini_dir=/t3/zotty", "--app_data_dir=antigravity-acp", "-p", "/usage",
            "--output-format", "json", "--log-file", str(state / "agy-antigravity_zotty.log")])
        self.assertEqual(call["ssh"], quota.AGY_ENVIRONMENT["SSH_CONNECTION"])

    def test_agy_failures_become_read_errors(self):
        instance = quota.AntigravityInstance("antigravity", "Antigravity Tiso", Path("/t3/tiso"))
        cases = {"time.sleep(30)": "did not answer", "print('not json')": "no quota",
            "print(json.dumps({'status': 'ERROR', 'response': 'You are not logged in.'}))": "You are not logged in.",
            "print(json.dumps({'status': 'ERROR', 'response': '', 'error': 'Eligibility check failed.\\n\\nhttps://x'}))":
                "agy could not read the quota: Eligibility check failed."}

        for body, message in cases.items():
            with self.subTest(body=body):
                agy, _, state = self.fake_agy(body)
                started = time.monotonic()

                with self.assertRaises(ReadError) as failure:
                    quota.run_agy_usage(instance, agy, 1, state)

                self.assertIn(message, str(failure.exception))
                self.assertLess(time.monotonic() - started, 10)

        with self.assertRaises(ReadError):
            quota.run_agy_usage(instance, os.path.join(state, "missing-agy"), 1, state)

    def test_a_log_without_a_sign_in_line_gives_no_email(self):
        reply = {"status": "SUCCESS", "command": {"name": "usage", "data": AGY_USAGE}}
        agy, _, state = self.fake_agy(f"print({json.dumps(json.dumps(reply))})")
        instance = quota.AntigravityInstance("antigravity", "Antigravity Tiso", Path("/t3/tiso"))

        self.assertEqual(quota.run_agy_usage(instance, agy, 10, state).email, None)


if __name__ == "__main__":
    unittest.main()
