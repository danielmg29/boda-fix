"""Four generic views serve every registered model. Adding a model adds zero lines here."""
import csv
import io
import json

from django.http import JsonResponse, StreamingHttpResponse

from core import operations as ops
from core.http import respond
from core.operations.registry import spec_for
from core.pipeline import pipeline, tenant_api
from core.result import ErrorCode, err

MAX_BODY = 1_048_576   # 1 MB


async def read_json(request, max_bytes: int = MAX_BODY):
    if len(request.body) > max_bytes:
        return None, err(ErrorCode.LIMIT_EXCEEDED, "body too large")
    try:
        return (json.loads(request.body or b"{}"), None)
    except json.JSONDecodeError:
        return None, err(ErrorCode.VALIDATION, "body is not valid JSON")


def _version(request) -> int:
    try:
        return int(request.headers.get("If-Match", "").strip('"'))
    except ValueError:
        return 0


def _respond_replay_or(result, created=False):
    if isinstance(result, tuple) and result[0] == "replay":
        status, body = result[1]
        return JsonResponse(body, status=status, safe=False, headers={"Idempotent-Replay": "true"})
    return respond(result, created=created)


@pipeline(*tenant_api)
async def collection(conn):
    key = conn.assigns["model"]
    if conn.request.method == "GET":
        return respond(await ops.list_(key, conn.member, conn.request.GET))
    if conn.request.method == "POST":
        body, problem = await read_json(conn.request)
        if problem:
            return respond(problem)
        result = await ops.create(key, conn.member, body, conn.request.headers.get("Idempotency-Key"))
        return _respond_replay_or(result, created=True)
    return JsonResponse({"code": "METHOD_NOT_ALLOWED"}, status=405)


@pipeline(*tenant_api)
async def item(conn):
    key, pk = conn.assigns["model"], conn.assigns["pk"]
    if conn.request.method == "GET":
        result = await ops.get(key, conn.member, pk)
        version = getattr(result, "value", {}).get("version")
        return respond(result, headers={"ETag": f'"{version}"'} if version else None)
    if conn.request.method == "PATCH":
        version = _version(conn.request)
        if not version:
            return JsonResponse({"code": "VALIDATION", "detail": "If-Match header required",
                                 "fields": {}, "retryable": False}, status=428)
        body, problem = await read_json(conn.request)
        if problem:
            return respond(problem)
        return respond(await ops.update(key, conn.member, pk, body, version))
    return JsonResponse({"code": "METHOD_NOT_ALLOWED"}, status=405)


@pipeline(*tenant_api)
async def command(conn):
    if conn.request.method != "POST":
        return JsonResponse({"code": "METHOD_NOT_ALLOWED"}, status=405)
    body, problem = await read_json(conn.request)
    if problem:
        return respond(problem)
    result = await ops.run_command(conn.assigns["model"], conn.member, conn.assigns["pk"],
                                   conn.assigns["command"], body, _version(conn.request),
                                   conn.request.headers.get("Idempotency-Key"))
    return _respond_replay_or(result)


@pipeline(*tenant_api, deadline=120.0)
async def export(conn):
    """Stream a CSV one row at a time. Memory stays flat whether there are 10 or 50,000 rows."""
    spec = spec_for(conn.assigns["model"])
    if not spec.exportable:
        return respond(err(ErrorCode.NOT_FOUND, "export not available"))
    names = [n for n, f in spec.fields.items()
             if not f.secret and spec.can_read_field(conn.member, n) and f.widget != "hidden"]
    qs = spec.scoped_queryset(conn.member).order_by(*spec.ordering)

    async def rows():
        buffer = io.StringIO()
        writer = csv.writer(buffer)
        writer.writerow([spec.field(n).label for n in names])
        count = 0
        async for obj in qs.aiterator(chunk_size=500):        # a server-side cursor, 500 at a time
            count += 1
            if count > spec.max_export_rows:
                writer.writerow(["# truncated: export limit reached"])
                break
            values = []
            for n in names:
                v = spec.field(n).value_of(obj)
                values.append(v["display"] if isinstance(v, dict) else ("" if v is None else v))
            writer.writerow(values)
            yield buffer.getvalue()
            buffer.seek(0)
            buffer.truncate(0)
        yield buffer.getvalue()

    response = StreamingHttpResponse(rows(), content_type="text/csv")
    response["Content-Disposition"] = f'attachment; filename="{spec.key}-export.csv"'
    return response
