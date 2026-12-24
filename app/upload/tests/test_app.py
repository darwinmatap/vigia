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

from botocore.exceptions import (
    BotoCoreError,
    ClientError,
    EndpointConnectionError,
    NoCredentialsError,
)

SRC_DIR = str(Path(__file__).resolve().parent.parent / "src")
if SRC_DIR not in sys.path:
    sys.path.insert(0, SRC_DIR)

import app as app_module  # noqa: E402

FAKE_CREDENTIALS = {
    # Shaped like a role's temporary credentials; never real.
    "AWS_ACCESS_KEY_ID": "testing",
    "AWS_SECRET_ACCESS_KEY": "testing",
    "AWS_SESSION_TOKEN": "testing",
    "AWS_REGION": "us-east-1",
}

# Keep boto3 away from the developer's real ~/.aws files and from the EC2
# instance metadata service, so no test can pick up real settings or reach
# the network while resolving credentials.
ISOLATION_ENV = {
    "AWS_CONFIG_FILE": os.devnull,
    "AWS_SHARED_CREDENTIALS_FILE": os.devnull,
    "AWS_EC2_METADATA_DISABLED": "true",
}

# Removed explicitly even though the environment is cleared, so that a
# later change to set_env cannot let a real profile leak back in.
FORBIDDEN_ENV_VARS = ("AWS_PROFILE", "AWS_DEFAULT_PROFILE")

BASE_CONFIG_ENV = {
    **FAKE_CREDENTIALS,
    **ISOLATION_ENV,
    "BUCKET_NAME": "test-vigia-bucket",
}

SECRET_MESSAGE = "secret-detail-arn:aws:iam::123456789012:role/should-not-leak"


def _blocked_connect(*args, **kwargs):
    raise AssertionError("tests must not open network connections")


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
        # patch.dict restores the original environment on cleanup.
        self._env_patcher = mock.patch.dict(os.environ, {}, clear=True)
        self._env_patcher.start()
        self.addCleanup(self._env_patcher.stop)

        # Any attempt to open a socket fails the test; restored on cleanup.
        for target in ("socket.socket.connect", "socket.socket.connect_ex"):
            patcher = mock.patch(target, _blocked_connect)
            patcher.start()
            self.addCleanup(patcher.stop)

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
        for name in FORBIDDEN_ENV_VARS:
            os.environ.pop(name, None)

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

    def test_upload_prefix_not_matching_pattern_is_configuration_error(self) -> None:
        for bad_prefix in (
            "uploads",
            "Uploads/",
            "/uploads/",
            "../",
            "up/loads/",
            "uploads//",
            "",
            "uploads/\n",
            "up_loads/",
            "uploads/ ",
        ):
            with self.subTest(bad_prefix=bad_prefix):
                self._reset_module_state()
                result = self.invoke(
                    {"content_type": "application/pdf", "size": 10},
                    overrides={"UPLOAD_PREFIX": bad_prefix},
                )
                self.assertEqual(
                    result, {"status": "error", "error": "configuration_error"}
                )

    def test_valid_upload_prefix_is_accepted(self) -> None:
        for good_prefix in ("uploads/", "in-coming-2/"):
            with self.subTest(good_prefix=good_prefix):
                self._reset_module_state()
                result = self.invoke(
                    {"content_type": "application/pdf", "size": 10},
                    overrides={"UPLOAD_PREFIX": good_prefix},
                )
                self.assertEqual(result["status"], "ok")
                self.assertTrue(result["key"].startswith(good_prefix))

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


class SigningErrorTests(UploadLambdaTestCase):
    def _failing_errors(self) -> list[Exception]:
        return [
            BotoCoreError(),
            NoCredentialsError(),
            EndpointConnectionError(endpoint_url=f"https://{SECRET_MESSAGE}"),
            ClientError(
                {"Error": {"Code": "AccessDenied", "Message": SECRET_MESSAGE}},
                "GeneratePresignedPost",
            ),
        ]

    def test_signing_errors_return_internal_error_without_details(self) -> None:
        for error in self._failing_errors():
            with self.subTest(error=type(error).__name__):
                self._reset_module_state()
                self.set_env()
                fake_client = mock.Mock()
                fake_client.generate_presigned_post.side_effect = error
                app_module._s3_client = fake_client

                with self.assertLogs(app_module.logger, level="INFO") as captured:
                    result = app_module.handler(
                        {"content_type": "application/pdf", "size": 10},
                        FakeContext(),
                    )

                self.assertEqual(result, {"status": "error", "error": "internal_error"})
                fake_client.generate_presigned_post.assert_called_once()

                joined = "\n".join(captured.output)
                serialized_result = json.dumps(result)
                for text in (joined, serialized_result):
                    self.assertNotIn("Traceback", text)
                    self.assertNotIn(SECRET_MESSAGE, text)
                    self.assertNotIn(str(error), text)

                self.assertEqual(len(captured.records), 1)
                self.assertIsNone(captured.records[0].exc_info)
                record = json.loads(captured.output[0].split(":", 2)[-1])
                self.assertEqual(
                    record,
                    {
                        "aws_request_id": "req-1234",
                        "result": "error",
                        "error_type": type(error).__name__,
                    },
                )

    def test_unexpected_exceptions_are_not_swallowed(self) -> None:
        self.set_env()
        fake_client = mock.Mock()
        fake_client.generate_presigned_post.side_effect = ValueError("boom")
        app_module._s3_client = fake_client

        with self.assertRaises(ValueError):
            app_module.handler(
                {"content_type": "application/pdf", "size": 10}, FakeContext()
            )


class IsolationTests(UploadLambdaTestCase):
    def test_environment_is_isolated_from_real_aws_settings(self) -> None:
        os.environ["AWS_PROFILE"] = "real-profile"
        os.environ["AWS_DEFAULT_PROFILE"] = "real-profile"
        self.set_env()

        for name in FORBIDDEN_ENV_VARS:
            self.assertNotIn(name, os.environ)
        for name, value in {**FAKE_CREDENTIALS, **ISOLATION_ENV}.items():
            self.assertEqual(os.environ[name], value)

    def test_network_connections_are_blocked(self) -> None:
        import socket

        sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        try:
            with self.assertRaises(AssertionError):
                sock.connect(("127.0.0.1", 9))
        finally:
            sock.close()


if __name__ == "__main__":
    unittest.main()
