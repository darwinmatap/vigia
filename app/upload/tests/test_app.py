"""Unit tests for the Vigia upload Lambda.

No network access and no real AWS credentials are used: boto3's
generate_presigned_post computes a SigV4 signature purely from local
inputs, so fake access keys are enough to exercise the real signing path
offline.
"""

from __future__ import annotations

import base64
import importlib
import json
import os
import sys
import unittest
from datetime import datetime, timezone
from pathlib import Path
from unittest import mock

SRC_DIR = str(Path(__file__).resolve().parent.parent / "src")
if SRC_DIR not in sys.path:
    sys.path.insert(0, SRC_DIR)

import app as app_module  # noqa: E402

FAKE_CREDENTIALS = {
    "AWS_ACCESS_KEY_ID": "AKIAFAKEFAKEFAKEFAKE",
    "AWS_SECRET_ACCESS_KEY": "fakefakefakefakefakefakefakefakefakefake",
    "AWS_REGION": "us-east-1",
}

BASE_CONFIG_ENV = {
    **FAKE_CREDENTIALS,
    "BUCKET_NAME": "test-vigia-bucket",
}


class FakeContext:
    def __init__(self, aws_request_id: str = "req-1234") -> None:
        self.aws_request_id = aws_request_id


def decode_policy(fields: dict) -> dict:
    return json.loads(base64.b64decode(fields["policy"]))


def conditions_as_list(policy: dict) -> list:
    return policy["conditions"]


class UploadLambdaTestCase(unittest.TestCase):
    def setUp(self) -> None:
        app_module._app_config = None
        app_module._s3_client = None
        self._env_patcher = mock.patch.dict(os.environ, {}, clear=True)
        self._env_patcher.start()
        self.addCleanup(self._env_patcher.stop)
        self.addCleanup(self._reset_module_state)

    def _reset_module_state(self) -> None:
        app_module._app_config = None
        app_module._s3_client = None

    def set_env(self, overrides: dict | None = None) -> None:
        env = dict(BASE_CONFIG_ENV)
        if overrides:
            env.update(overrides)
        os.environ.clear()
        os.environ.update(env)

    def invoke(self, event, overrides: dict | None = None) -> dict:
        self.set_env(overrides)
        return app_module.handler(event, FakeContext())


class HappyPathTests(UploadLambdaTestCase):
    def test_valid_pdf_upload_is_signed_correctly(self) -> None:
        before = datetime.now(timezone.utc)
        result = self.invoke({"content_type": "application/pdf", "size": 1024})
        after = datetime.now(timezone.utc)

        self.assertEqual(result["status"], "ok")
        self.assertEqual(result["expires_in"], 300)

        key = result["key"]
        self.assertTrue(key.startswith("uploads/"))
        self.assertTrue(key.endswith(".pdf"))

        upload = result["upload"]
        self.assertIn("url", upload)
        self.assertIn("fields", upload)

        policy = decode_policy(upload["fields"])
        expiration = datetime.strptime(
            policy["expiration"], "%Y-%m-%dT%H:%M:%SZ"
        ).replace(tzinfo=timezone.utc)

        self.assertGreater(expiration, before)
        self.assertLessEqual((expiration - before).total_seconds(), 300)
        self.assertLessEqual((expiration - after).total_seconds(), 300)

        conditions = conditions_as_list(policy)
        self.assertIn({"Content-Type": "application/pdf"}, conditions)
        self.assertIn(["content-length-range", 1024, 1024], conditions)
        self.assertIn({"bucket": "test-vigia-bucket"}, conditions)
        self.assertIn({"key": key}, conditions)

        for condition in conditions:
            if isinstance(condition, dict):
                for field_name in condition:
                    lowered = field_name.lower()
                    self.assertNotIn("server-side-encryption", lowered)
                    self.assertNotIn("acl", lowered)
                    self.assertNotIn("tagging", lowered)

        for field_name in upload["fields"]:
            lowered = field_name.lower()
            self.assertNotIn("server-side-encryption", lowered)
            self.assertNotIn("acl", lowered)
            self.assertNotIn("tagging", lowered)

    def test_png_and_jpeg_map_to_expected_extensions(self) -> None:
        png_result = self.invoke({"content_type": "image/png", "size": 10})
        jpeg_result = self.invoke({"content_type": "image/jpeg", "size": 10})

        self.assertTrue(png_result["key"].endswith(".png"))
        self.assertTrue(jpeg_result["key"].endswith(".jpg"))

    def test_keys_never_contain_client_data_and_are_unique(self) -> None:
        result_a = self.invoke({"content_type": "application/pdf", "size": 777})
        result_b = self.invoke({"content_type": "application/pdf", "size": 777})

        self.assertNotEqual(result_a["key"], result_b["key"])
        self.assertNotIn("777", result_a["key"])
        self.assertNotIn("777", result_b["key"])

    def test_custom_upload_prefix_and_ttl_are_honored(self) -> None:
        result = self.invoke(
            {"content_type": "application/pdf", "size": 10},
            overrides={"UPLOAD_PREFIX": "incoming/", "URL_TTL_SECONDS": "120"},
        )

        self.assertTrue(result["key"].startswith("incoming/"))
        self.assertEqual(result["expires_in"], 120)


class RequestValidationTests(UploadLambdaTestCase):
    def test_event_not_a_dict_is_rejected(self) -> None:
        for bad_event in (None, "oops", 42, 3.14, [1, 2], True):
            with self.subTest(bad_event=bad_event):
                result = self.invoke(bad_event)
                self.assertEqual(result, {"status": "error", "error": "invalid_request"})

    def test_missing_key_is_rejected(self) -> None:
        for bad_event in (
            {},
            {"content_type": "application/pdf"},
            {"size": 10},
        ):
            with self.subTest(bad_event=bad_event):
                result = self.invoke(bad_event)
                self.assertEqual(result, {"status": "error", "error": "invalid_request"})

    def test_extra_key_is_rejected(self) -> None:
        result = self.invoke(
            {"content_type": "application/pdf", "size": 10, "extra": "nope"}
        )
        self.assertEqual(result, {"status": "error", "error": "invalid_request"})

    def test_unsupported_content_type_is_rejected(self) -> None:
        for bad_type in (
            "text/plain",
            "application/pdf; charset=utf-8",
            "Application/PDF",
            "image/PNG",
            "image/gif",
            "",
            123,
            None,
        ):
            with self.subTest(bad_type=bad_type):
                result = self.invoke({"content_type": bad_type, "size": 10})
                self.assertEqual(result, {"status": "error", "error": "unsupported_type"})

    def test_invalid_size_type_is_rejected(self) -> None:
        for bad_size in (True, False, "10", 10.5, None, [10], {"x": 1}):
            with self.subTest(bad_size=bad_size):
                result = self.invoke(
                    {"content_type": "application/pdf", "size": bad_size}
                )
                self.assertEqual(result, {"status": "error", "error": "invalid_size"})

    def test_out_of_range_size_is_rejected(self) -> None:
        for bad_size in (0, -1, -1000):
            with self.subTest(bad_size=bad_size):
                result = self.invoke(
                    {"content_type": "application/pdf", "size": bad_size}
                )
                self.assertEqual(result, {"status": "error", "error": "invalid_size"})

    def test_size_over_max_bytes_is_too_large(self) -> None:
        result = self.invoke(
            {"content_type": "application/pdf", "size": 2000},
            overrides={"MAX_BYTES": "1000"},
        )
        self.assertEqual(result, {"status": "error", "error": "too_large"})

    def test_size_equal_to_max_bytes_is_accepted(self) -> None:
        result = self.invoke(
            {"content_type": "application/pdf", "size": 1000},
            overrides={"MAX_BYTES": "1000"},
        )
        self.assertEqual(result["status"], "ok")


class ConfigurationTests(UploadLambdaTestCase):
    def test_missing_bucket_name_is_configuration_error(self) -> None:
        self.set_env()
        del os.environ["BUCKET_NAME"]
        result = app_module.handler(
            {"content_type": "application/pdf", "size": 10}, FakeContext()
        )
        self.assertEqual(result, {"status": "error", "error": "configuration_error"})

    def test_blank_bucket_name_is_configuration_error(self) -> None:
        result = self.invoke(
            {"content_type": "application/pdf", "size": 10},
            overrides={"BUCKET_NAME": "   "},
        )
        self.assertEqual(result, {"status": "error", "error": "configuration_error"})

    def test_upload_prefix_without_trailing_slash_is_configuration_error(self) -> None:
        result = self.invoke(
            {"content_type": "application/pdf", "size": 10},
            overrides={"UPLOAD_PREFIX": "uploads"},
        )
        self.assertEqual(result, {"status": "error", "error": "configuration_error"})

    def test_invalid_max_bytes_is_configuration_error(self) -> None:
        for bad_value in ("0", "-5", "not-a-number", ""):
            with self.subTest(bad_value=bad_value):
                result = self.invoke(
                    {"content_type": "application/pdf", "size": 10},
                    overrides={"MAX_BYTES": bad_value},
                )
                self.assertEqual(
                    result, {"status": "error", "error": "configuration_error"}
                )

    def test_invalid_url_ttl_is_configuration_error(self) -> None:
        for bad_value in ("0", "-1", "301", "not-a-number"):
            with self.subTest(bad_value=bad_value):
                result = self.invoke(
                    {"content_type": "application/pdf", "size": 10},
                    overrides={"URL_TTL_SECONDS": bad_value},
                )
                self.assertEqual(
                    result, {"status": "error", "error": "configuration_error"}
                )

    def test_url_ttl_at_max_is_accepted(self) -> None:
        result = self.invoke(
            {"content_type": "application/pdf", "size": 10},
            overrides={"URL_TTL_SECONDS": "300"},
        )
        self.assertEqual(result["status"], "ok")


class LoggingTests(UploadLambdaTestCase):
    def test_success_log_excludes_secrets_and_contains_expected_fields(self) -> None:
        self.set_env()
        with self.assertLogs(app_module.logger, level="INFO") as captured:
            result = app_module.handler(
                {"content_type": "application/pdf", "size": 10}, FakeContext()
            )

        self.assertEqual(result["status"], "ok")
        joined = "\n".join(captured.output)

        self.assertNotIn(result["upload"]["url"], joined)
        sensitive_fields = {"policy", "x-amz-signature", "x-amz-credential", "x-amz-date"}
        for field_name, field_value in result["upload"]["fields"].items():
            if field_name.lower() in sensitive_fields:
                self.assertNotIn(field_value, joined)
        self.assertNotIn("policy", joined)
        self.assertNotIn("x-amz-signature", joined)
        self.assertNotIn("x-amz-credential", joined)

        record = json.loads(captured.output[0].split(":", 2)[-1])
        self.assertEqual(record["aws_request_id"], "req-1234")
        self.assertEqual(record["result"], "ok")
        self.assertEqual(record["content_type"], "application/pdf")
        self.assertEqual(record["size"], 10)
        self.assertEqual(record["key"], result["key"])

    def test_error_log_does_not_echo_client_input(self) -> None:
        self.set_env()
        with self.assertLogs(app_module.logger, level="INFO") as captured:
            result = app_module.handler(
                {"content_type": "text/plain", "size": 10}, FakeContext()
            )

        self.assertEqual(result["error"], "unsupported_type")
        joined = "\n".join(captured.output)
        self.assertNotIn("text/plain", joined)


if __name__ == "__main__":
    unittest.main()
