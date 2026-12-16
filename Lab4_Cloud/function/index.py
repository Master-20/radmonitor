"""Yandex API Gateway, payload_format_version 2.0. Вход — index.handler."""
import asyncio
from urllib.parse import unquote

from mangum import Mangum

from server.main import app

serve = Mangum(app, lifespan="off")


def handler(event, context):
    if event.get("version") != "2.0" or not event.get("requestContext", {}).get("http"):
        return {"statusCode": 400, "headers": {"content-type": "application/json"},
                "body": '{"detail":"Use API Gateway payload 2.0"}', "isBase64Encoded": False}
    # В URL идентификатор станции может содержать закодированное двоеточие.
    http = event["requestContext"]["http"]
    http["path"] = unquote(event.get("rawPath") or http["path"])
    http.setdefault("sourceIp", "127.0.0.1")
    try:
        loop = asyncio.get_event_loop()
    except RuntimeError:
        loop = None
    if loop is None or loop.is_closed():
        asyncio.set_event_loop(asyncio.new_event_loop())
    response = serve(event, context)
    for name in ("content-length", "connection", "transfer-encoding"):
        response.get("headers", {}).pop(name, None)
    return response
