"""The HTTP side: serves /v1/ data, /media/ streams, and POST /control."""

import sys

sys.dont_write_bytecode = True

import json
import re
import select
import socket
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Callable, Optional
from urllib.parse import urlsplit

import controls
import hls
import render
from model import State, Video

MEDIA = Path(__file__).parent / "media"
HANG_SECONDS = 60
MAX_BODY = 65_536
DRAIN_LIMIT = 1_048_576
BODY_EXAMPLE = '{"advance":0}'
SERVED = "GET /v1/..., GET /media/..., POST /control"
IMAGE = re.compile(r"^(images/[A-Za-z0-9_-]+-(wide|small)|photos/photo-\d+)\.jpg$")
SEGMENT = re.compile(r"^(\d+)\.ts$")
TYPES = {
    ".json": "application/json",
    ".m3u8": "application/vnd.apple.mpegurl",
    ".vtt": "text/vtt",
}


class World:
    def __init__(self, state: State, clock: Callable[[], float] = time.time):
        self.state, self.clock, self.lock = state, clock, threading.Lock()


def control_flags(state: State) -> dict:
    return {"frozen": state.frozen is not None, "down": state.down, "hang": state.hang}


def inspect_step(host: str) -> dict:
    command = "curl -s --max-time 5 http://%s/v1/catalog.json" % host
    return {"action": "inspect-state", "command": command, "docs": None}


def control_step(host: str, request: dict) -> dict:
    body = json.dumps(request, separators=(",", ":"))
    command = "curl -s --max-time 5 -X POST http://%s/control -d '%s'" % (host, body)
    return {"action": "send-control", "command": command, "docs": None}


class Handler(BaseHTTPRequestHandler):
    world: World
    note = ""
    reason = ""

    def log_request(self, code="-", size="-"):
        status = int(code)
        command = getattr(self, "command", None) or ""
        path = getattr(self, "path", "")
        if status >= 400 or path == "/control":
            sys.stderr.write(
                "%s %s%s -> %d%s\n" % (command, path, self.note, status, self.reason)
            )

    def log_message(self, format, *args):
        sys.stderr.write("%s\n" % (format % args))

    @property
    def host(self) -> str:
        return self.headers.get("Host") or "%s:%d" % self.server.server_address[:2]

    def send_bytes(
        self, status: int, body: bytes, kind: str, headers: Optional[dict] = None
    ):
        self.send_response(status)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        for key, value in (headers or {}).items():
            self.send_header(key, value)
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def send_json(self, status: int, body: dict, headers: Optional[dict] = None):
        self.send_bytes(
            status,
            (json.dumps(body, indent=2) + "\n").encode(),
            "application/json",
            headers,
        )

    def fail(
        self,
        status: int,
        reason: str,
        message: str,
        extra: Optional[dict] = None,
        headers: Optional[dict] = None,
        step: Optional[dict] = None,
    ):
        body = {"ok": False, "reason": reason, "message": message, "status": status}
        body.update(extra or {})
        if urlsplit(self.path).path == "/control":
            flags = control_flags(self.world.state)
            body.update(flags)
            if flags["frozen"]:
                body["message"] += (
                    " Freeze is on, so the data files show an earlier state."
                )
        body["next_step"] = step or inspect_step(self.host)
        self.reason = " " + reason
        self.send_json(status, body, headers)

    def not_found(self):
        self.fail(
            404,
            "not-found",
            "Nothing is served at %s. Served: %s." % (self.path, SERVED),
        )

    def wrong_method(self):
        path = urlsplit(self.path).path
        if path == "/control":
            allowed = "POST"
        elif path.startswith(("/v1/", "/media/")):
            allowed = "GET, HEAD"
        else:
            return self.not_found()
        self.fail(
            405,
            "method-not-allowed",
            "%s is not allowed here; use %s." % (self.command, allowed),
            headers={"Allow": allowed},
        )

    do_PUT = do_DELETE = do_PATCH = wrong_method

    def do_HEAD(self):
        self.do_GET()

    def do_GET(self):
        now, path = self.world.clock(), urlsplit(self.path).path
        state = self.world.state
        if path.startswith("/v1/"):
            self.serve_data(state, path[len("/v1/") :], now)
        elif path.startswith("/media/"):
            self.serve_media(state, path[len("/media/") :], now)
        elif path == "/control":
            self.wrong_method()
        else:
            self.not_found()

    def hold_connection(self, holds):
        deadline = time.monotonic() + HANG_SECONDS
        while holds() and time.monotonic() < deadline:
            readable = select.select([self.connection], [], [], 0.25)[0]
            if readable and not self.connection.recv(1, socket.MSG_PEEK):
                break
        self.close_connection = True

    def serve_data(self, state: State, rel: str, now: float):
        if state.hang:
            return self.hold_connection(lambda: self.world.state.hang)
        if state.down:
            return self.fail(
                503,
                "server-down",
                "The server is down (the down action is on).",
                step=control_step(self.host, {"down": "off"}),
            )
        if IMAGE.match(rel):
            return self.send_bytes(
                200,
                (MEDIA / ("small.jpg" if "-small" in rel else "wide.jpg")).read_bytes(),
                "image/jpeg",
            )
        if rel.startswith("launches/") and not state.launchfile:
            return self.not_found()
        published, at = state.published(int(now))
        host = self.host
        doc = render.document(
            published,
            rel,
            at,
            render.Urls("http://%s/v1" % host, "http://%s/media" % host),
        )
        if doc is None:
            return self.not_found()
        if isinstance(doc, dict):
            return self.send_json(200, doc)
        self.send_bytes(200, doc.encode(), TYPES.get(Path(rel).suffix, "text/plain"))

    def serve_media(self, state: State, rel: str, now: float):
        parts = rel.split("/")
        video = state.video(parts[0]) if len(parts) == 3 else None
        if video is None or parts[1] != video.stream_folder():
            return self.not_found()
        name = parts[2]
        if video.fault == "stall":
            return self.hold_connection(lambda: video.fault == "stall")
        if video.fault == "break":
            return self.not_found()
        if video.fault == "drop":
            return self.fail(
                503,
                "stream-dropped",
                "The stream for %s is dropped." % video.id,
                step=control_step(self.host, {"restore": video.id}),
            )
        if (
            video.fault == "redirect"
            and name == "master.m3u8"
            and not self.host.startswith("localhost")
        ):
            location = "http://localhost:%d/media/%s" % (
                self.server.server_address[1],
                rel,
            )
            return self.send_bytes(302, b"", "text/plain", {"Location": location})
        segment = SEGMENT.match(name)
        if segment:
            data = (MEDIA / hls.segment_file(int(segment.group(1)))).read_bytes()
            return self.send_bytes(200, data, "video/mp2t")
        if name == "master.m3u8":
            return self.send_bytes(200, hls.master_playlist().encode(), TYPES[".m3u8"])
        if name == "video.m3u8":
            return self.send_bytes(
                200, media_playlist(state, video, now).encode(), TYPES[".m3u8"]
            )
        self.not_found()

    def read_body(self) -> Optional[bytes]:
        header = self.headers.get("Content-Length") or "0"
        try:
            length = int(header)
        except ValueError:
            length = -1
        if length < 0:
            self.fail(
                400,
                "bad-length",
                "Content-Length must be a whole number of bytes.",
                {"value": header},
            )
            return None
        if length > MAX_BODY:
            self.rfile.read(min(length, DRAIN_LIMIT))
            self.fail(
                413,
                "body-too-large",
                "The body is over %d bytes." % MAX_BODY,
                {"value": length},
            )
            return None
        return self.rfile.read(length)

    def do_POST(self):
        if urlsplit(self.path).path != "/control":
            return self.wrong_method()
        if self.headers.get("Origin"):
            return self.fail(
                403,
                "web-page-origin",
                "Requests from a web page are refused. Send /control with curl.",
                {"value": self.headers.get("Origin")},
            )
        raw = self.read_body()
        if raw is None:
            return
        if not raw.strip():
            return self.fail(
                400,
                "empty-body",
                "The body is empty. Send a JSON object of actions, such as %s."
                % BODY_EXAMPLE,
            )
        try:
            body = json.loads(raw)
        except ValueError as error:
            return self.fail(
                400,
                "bad-json",
                "The body is not JSON: %s." % error,
                {"value": raw[:200].decode("utf-8", "replace")},
            )
        if not isinstance(body, dict) or not body:
            return self.fail(
                400,
                "bad-body",
                "Send a JSON object of actions, such as %s." % BODY_EXAMPLE,
                {"value": body},
            )
        self.note = "".join(" %s=%s" % (k, json.dumps(v)[:80]) for k, v in body.items())
        with self.world.lock:
            try:
                self.world.state = controls.apply_all(
                    self.world.state, body, int(self.world.clock())
                )
            except controls.ControlError as error:
                extra = {"value": error.value, "action": error.action, "applied": {}}
                if error.choices:
                    extra["choices"] = error.choices
                return self.fail(error.status, error.reason, error.message, extra)
            state = self.world.state
        self.send_json(
            200,
            {
                "ok": True,
                "applied": body,
                "scenario": state.scenario,
                **control_flags(state),
            },
        )


def media_playlist(state: State, video: Video, now: float) -> str:
    start = state.at(video.date)
    if video.stream_folder() == "live":
        ended_at = state.at(video.ended) if video.ended is not None else None
        return hls.media_playlist(
            start, hls.live_count(start, now, ended_at), ended_at is not None, "EVENT"
        )
    return hls.media_playlist(start, hls.vod_count(video.duration or 0), True, "VOD")


def make_server(world: World, bind: str, port: int) -> ThreadingHTTPServer:
    handler = type("BoundHandler", (Handler,), {"world": world})
    return ThreadingHTTPServer((bind, port), handler)
