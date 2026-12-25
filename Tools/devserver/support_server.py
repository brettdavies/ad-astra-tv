import sys

sys.dont_write_bytecode = True

import http.client
import io
import json
import threading
import unittest
from pathlib import Path
from unittest import mock

import scenarios
import server
from test_scenarios import NOW

HERE = Path(__file__).parent


class Clock:
    def __init__(self, t=NOW):
        self.t = t

    def __call__(self):
        return self.t


class ServerCase(unittest.TestCase):
    scenario = "one-live"

    def setUp(self):
        quiet = mock.patch.object(sys, "stderr", io.StringIO())
        quiet.start()
        self.addCleanup(quiet.stop)
        self.clock = Clock()
        world = server.World(scenarios.build(self.scenario, NOW), self.clock)
        self.server = server.make_server(world, "127.0.0.1", 0)
        self.port = self.server.server_address[1]
        threading.Thread(
            target=self.server.serve_forever, args=(0.01,), daemon=True
        ).start()
        self.addCleanup(self.server.server_close)
        self.addCleanup(self.server.shutdown)

    def request(self, method, path, body=None, host=None, timeout=5):
        conn = http.client.HTTPConnection("127.0.0.1", self.port, timeout=timeout)
        try:
            conn.request(
                method, path, body=body, headers={"Host": host} if host else {}
            )
            response = conn.getresponse()
            return response.status, response, response.read()
        finally:
            conn.close()

    def get(self, path, **kwargs):
        return self.request("GET", path, **kwargs)

    def get_json(self, path):
        status, _, data = self.get(path)
        return status, json.loads(data)

    def control(self, **actions):
        status, _, data = self.request("POST", "/control", body=json.dumps(actions))
        return status, json.loads(data)

    def catalog(self):
        return self.get_json("/v1/catalog.json")[1]

    def video(self, video_id):
        return next(v for v in self.catalog()["videos"] if v["id"] == video_id)

    def playlist(self, video_id, folder="live"):
        status, _, data = self.get("/media/%s/%s/video.m3u8" % (video_id, folder))
        self.assertEqual(status, 200)
        return data.decode()
