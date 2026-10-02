"""Result: every operation returns Ok(value) or Err(error) instead of raising.

Borrowed from Rust. A caller cannot forget that an operation can fail, because the
failure is part of what comes back.
"""
from __future__ import annotations

from dataclasses import dataclass
from enum import StrEnum
from typing import NoReturn


class ErrorCode(StrEnum):
    NOT_FOUND = "NOT_FOUND"
    VALIDATION = "VALIDATION"
    UNAUTHENTICATED = "UNAUTHENTICATED"
    FORBIDDEN = "FORBIDDEN"
    CONFLICT = "CONFLICT"            # someone else saved first (stale version)
    DUPLICATE = "DUPLICATE"          # a unique rule was broken
    RATE_LIMITED = "RATE_LIMITED"
    LIMIT_EXCEEDED = "LIMIT_EXCEEDED"
    UNAVAILABLE = "UNAVAILABLE"


# One table describes every error: its HTTP status, whether a retry can help, and the
# default message. It is exported into the contract, so the web app never hard-codes it.
ERRORS: dict[ErrorCode, dict] = {
    ErrorCode.NOT_FOUND: {"status": 404, "retryable": False, "message": "We could not find that record."},
    ErrorCode.VALIDATION: {"status": 422, "retryable": False, "message": "Please check the highlighted fields."},
    ErrorCode.UNAUTHENTICATED: {"status": 401, "retryable": False, "message": "Please sign in again."},
    ErrorCode.FORBIDDEN: {"status": 403, "retryable": False, "message": "Your role cannot do that."},
    ErrorCode.CONFLICT: {"status": 409, "retryable": False,
                         "message": "Someone else changed this record. Reload and try again."},
    ErrorCode.DUPLICATE: {"status": 409, "retryable": False, "message": "A record with these values already exists."},
    ErrorCode.RATE_LIMITED: {"status": 429, "retryable": True, "message": "Too many requests. Wait a moment."},
    ErrorCode.LIMIT_EXCEEDED: {"status": 413, "retryable": False, "message": "That request is too large."},
    ErrorCode.UNAVAILABLE: {"status": 503, "retryable": True, "message": "The service is busy. Try again."},
}


@dataclass(frozen=True, slots=True)
class AppError:
    code: ErrorCode
    detail: str
    fields: dict[str, list[str]] | None = None

    @property
    def retryable(self) -> bool:
        return ERRORS[self.code]["retryable"]


@dataclass(frozen=True, slots=True)
class Ok[T]:
    value: T


@dataclass(frozen=True, slots=True)
class Err:
    error: AppError


type Result[T] = Ok[T] | Err


def err(code: ErrorCode, detail: str, fields: dict[str, list[str]] | None = None) -> Err:
    """Small helper so business code reads like a sentence."""
    return Err(AppError(code, detail, fields))


def assert_never(value: NoReturn) -> NoReturn:
    raise AssertionError(f"unhandled case: {value!r}")
