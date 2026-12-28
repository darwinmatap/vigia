"""Lambda handler that issues presigned S3 POST uploads for Vigia.

Clients invoke this function directly over IAM (no public API). It never
touches object bytes: GuardDuty Malware Protection scans every upload after
it lands in S3, and the bucket policy keeps objects unreadable until they
carry the NO_THREATS_FOUND tag. This function only decides where an object
may land and how large it may be, then signs a POST policy for it.
"""

from __future__ import annotations

import json
import logging
import os
import re
import uuid
from dataclasses import dataclass
from typing import Any, Final

import boto3
from botocore.client import Config
from botocore.exceptions import BotoCoreError, ClientError

logger = logging.getLogger()
logger.setLevel(logging.INFO)

_ALLOWED_CONTENT_TYPES: Final[dict[str, str]] = {
    "application/pdf": ".pdf",
    "image/png": ".png",
    "image/jpeg": ".jpg",
}

_ALLOWED_EVENT_KEYS: Final[frozenset[str]] = frozenset({"content_type", "size"})

_DEFAULT_UPLOAD_PREFIX: Final[str] = "uploads/"
# Same rule as the vault Terraform module: ^[a-z0-9-]+/$. fullmatch is used
# instead of re.match with "$", which would also accept a trailing newline.
_UPLOAD_PREFIX_PATTERN: Final[re.Pattern[str]] = re.compile(r"[a-z0-9-]+/")
_DEFAULT_MAX_BYTES: Final[int] = 10_485_760
_DEFAULT_URL_TTL_SECONDS: Final[int] = 300
_MAX_URL_TTL_SECONDS: Final[int] = 300


class ConfigurationError(Exception):
    """Raised when the Lambda's environment configuration is invalid."""


class RequestError(Exception):
    """Raised for a rejected client request, carrying its error code."""

    def __init__(self, code: str) -> None:
        super().__init__(code)
        self.code = code


@dataclass(frozen=True, slots=True)
class AppConfig:
    """Validated, immutable configuration read once from the environment."""

    bucket_name: str
    upload_prefix: str
    max_bytes: int
    url_ttl_seconds: int


def _load_config() -> AppConfig:
    bucket_name = os.environ.get("BUCKET_NAME", "").strip()
    if not bucket_name:
        raise ConfigurationError("BUCKET_NAME is required")

    upload_prefix = os.environ.get("UPLOAD_PREFIX", _DEFAULT_UPLOAD_PREFIX)
    if _UPLOAD_PREFIX_PATTERN.fullmatch(upload_prefix) is None:
        raise ConfigurationError("UPLOAD_PREFIX must match ^[a-z0-9-]+/$")

    max_bytes = _parse_positive_int(
        os.environ.get("MAX_BYTES"), default=_DEFAULT_MAX_BYTES
    )
    if max_bytes is None:
        raise ConfigurationError("MAX_BYTES must be a positive integer")

    url_ttl_seconds = _parse_positive_int(
        os.environ.get("URL_TTL_SECONDS"), default=_DEFAULT_URL_TTL_SECONDS
    )
    if url_ttl_seconds is None or url_ttl_seconds > _MAX_URL_TTL_SECONDS:
        raise ConfigurationError(
            f"URL_TTL_SECONDS must be a positive integer <= {_MAX_URL_TTL_SECONDS}"
        )

    return AppConfig(
        bucket_name=bucket_name,
        upload_prefix=upload_prefix,
        max_bytes=max_bytes,
        url_ttl_seconds=url_ttl_seconds,
    )


def _parse_positive_int(raw: str | None, *, default: int) -> int | None:
    if raw is None:
        value = default
    else:
        try:
            value = int(raw)
        except ValueError:
            return None
    if value <= 0:
        return None
    return value


_app_config: AppConfig | None = None
_s3_client: Any = None


def _get_config() -> AppConfig:
    global _app_config
    if _app_config is None:
        _app_config = _load_config()
    return _app_config


def _get_s3_client() -> Any:
    global _s3_client
    if _s3_client is None:
        _s3_client = boto3.client(
            "s3",
            region_name=os.environ.get("AWS_REGION"),
            config=Config(signature_version="s3v4"),
        )
    return _s3_client


def _validate_event(event: Any) -> tuple[str, int]:
    if not isinstance(event, dict):
        raise RequestError("invalid_request")
    if set(event.keys()) != _ALLOWED_EVENT_KEYS:
        raise RequestError("invalid_request")

    content_type = event["content_type"]
    if not isinstance(content_type, str) or content_type not in _ALLOWED_CONTENT_TYPES:
        raise RequestError("unsupported_type")

    size = event["size"]
    if isinstance(size, bool) or not isinstance(size, int):
        raise RequestError("invalid_size")
    if size < 1:
        raise RequestError("invalid_size")

    return content_type, size


def _build_key(upload_prefix: str, extension: str) -> str:
    return f"{upload_prefix}{uuid.uuid4()}{extension}"


def _sign_upload(
    config: AppConfig, content_type: str, size: int, key: str
) -> dict[str, Any]:
    s3 = _get_s3_client()
    return s3.generate_presigned_post(
        Bucket=config.bucket_name,
        Key=key,
        Fields={"Content-Type": content_type},
        Conditions=[
            {"Content-Type": content_type},
            ["content-length-range", size, size],
        ],
        ExpiresIn=config.url_ttl_seconds,
    )


def _log(aws_request_id: str, result: str, **fields: Any) -> None:
    logger.info(json.dumps({"aws_request_id": aws_request_id, "result": result, **fields}))


def handler(event: Any, context: Any) -> dict[str, Any]:
    aws_request_id = getattr(context, "aws_request_id", "unknown")

    try:
        config = _get_config()
    except ConfigurationError:
        _log(aws_request_id, "configuration_error")
        return {"status": "error", "error": "configuration_error"}

    try:
        content_type, size = _validate_event(event)
    except RequestError as exc:
        _log(aws_request_id, exc.code)
        return {"status": "error", "error": exc.code}

    if size > config.max_bytes:
        _log(aws_request_id, "too_large", content_type=content_type, size=size)
        return {"status": "error", "error": "too_large"}

    extension = _ALLOWED_CONTENT_TYPES[content_type]
    key = _build_key(config.upload_prefix, extension)
    try:
        upload = _sign_upload(config, content_type, size, key)
    except (BotoCoreError, ClientError) as exc:
        # Only the exception class is logged: its message or traceback could
        # carry account, bucket or credential details.
        _log(aws_request_id, "error", error_type=type(exc).__name__)
        return {"status": "error", "error": "internal_error"}

    _log(aws_request_id, "ok", content_type=content_type, size=size, key=key)

    return {
        "status": "ok",
        "key": key,
        "expires_in": config.url_ttl_seconds,
        "upload": {"url": upload["url"], "fields": upload["fields"]},
    }
