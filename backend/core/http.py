"""Turns a Result into an HTTP response. The only place that knows status codes."""
from django.http import JsonResponse

from core.result import ERRORS, AppError, Err, Ok, assert_never


def error_body(error: AppError) -> dict:
    return {"code": error.code, "detail": error.detail,
            "fields": error.fields or {}, "retryable": error.retryable}


def respond(result, *, created: bool = False, headers: dict | None = None) -> JsonResponse:
    match result:
        case Ok(value):
            return JsonResponse(value, status=201 if created else 200, headers=headers, safe=False)
        case Err(error):
            return JsonResponse(error_body(error), status=ERRORS[error.code]["status"])
        case _:
            assert_never(result)
