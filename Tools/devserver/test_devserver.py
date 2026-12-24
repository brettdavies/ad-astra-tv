import sys

sys.dont_write_bytecode = True

import http.client
import io
import json
import re
import socket
import subprocess
import tempfile
import threading
import unittest
from pathlib import Path
from unittest import mock

import controls
import devserver
import hls
import render
import scenarios
import server
from test_scenarios import NOW, problems

HERE = Path(__file__).parent
SCRIPT = str(HERE / "devserver.py")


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


class DataTests(ServerCase):
    def test_manifest_addresses_follow_the_host_the_client_used(self):
        status, response, data = self.get("/v1/catalog.json", host="192.0.2.7:8791")
        text = data.decode()
        self.assertEqual(status, 200)
        self.assertIn('"http://192.0.2.7:8791/media/sample-1/live/master.m3u8"', text)
        self.assertIn('"http://192.0.2.7:8791/v1/launches/launch-1.json"', text)
        self.assertIsNotNone(response.getheader("Date"))
        self.assertEqual(response.getheader("Cache-Control"), "no-store")

    def test_the_served_files_have_the_required_fields(self):
        host = "127.0.0.1:%d" % self.port
        urls = render.Urls("http://%s/v1" % host, "http://%s/media" % host)
        files = {"catalog.json": self.catalog()}
        for entry in files["catalog.json"]["launches"]:
            files["launches/%s.json" % entry["id"]] = self.get_json(
                "/v1/launches/%s.json" % entry["id"]
            )[1]
        self.assertEqual(problems(files), [])
        self.assertTrue(
            files["catalog.json"]["launches"][0]["url"].startswith(urls.api)
        )

    def test_pictures_are_jpegs(self):
        for name in ("sample-1-wide", "sample-1-small"):
            status, response, data = self.get("/v1/images/%s.jpg" % name)
            self.assertEqual(
                (status, response.getheader("Content-Type")), (200, "image/jpeg")
            )
            self.assertTrue(data.startswith(b"\xff\xd8"))

    def test_unknown_paths_answer_404_as_json(self):
        for path in (
            "/v1/nope.json",
            "/v1/launches/none.json",
            "/nope",
            "/media/none/live/master.m3u8",
        ):
            status, _, data = self.get(path)
            self.assertEqual(status, 404, path)
            self.assertEqual(json.loads(data)["reason"], "not-found")

    def test_launchfile_off_answers_404_for_launch_files_only(self):
        self.control(launchfile="off")
        self.assertEqual(self.get("/v1/launches/launch-1.json")[0], 404)
        self.assertEqual(self.get("/v1/catalog.json")[0], 200)
        self.control(launchfile="on")
        self.assertEqual(self.get("/v1/launches/launch-1.json")[0], 200)

    def test_freeze_keeps_generated_at_while_the_clock_moves(self):
        self.control(freeze=True)
        first = self.catalog()["generatedAt"]
        self.clock.t += 40
        self.assertEqual(self.catalog()["generatedAt"], first)
        self.assertEqual(
            self.get_json("/v1/launches/launch-1.json")[1]["generatedAt"], first
        )

    def test_without_freeze_generated_at_follows_the_clock(self):
        first = self.catalog()["generatedAt"]
        self.clock.t += 40
        self.assertNotEqual(self.catalog()["generatedAt"], first)

    def test_advance_moves_the_planned_time_and_leaves_the_clock_check(self):
        self.control(scenario="nothing-live")
        before = self.get_json("/v1/launches/launch-2.json")[1]
        self.control(advance=60)
        after = self.get_json("/v1/launches/launch-2.json")[1]
        self.assertEqual(
            render.parse(before["plannedLiftoffAt"])
            - render.parse(after["plannedLiftoffAt"]),
            60,
        )
        self.assertEqual(before["clockCheckedAt"], after["clockCheckedAt"])

    def test_golive_lists_the_video_as_live_with_a_stream_address(self):
        self.assertEqual(self.video("sample-2")["state"], "upcoming")
        self.assertEqual(self.control(golive="sample-2")[0], 200)
        video = self.video("sample-2")
        self.assertEqual(video["state"], "live")
        self.assertIn("streamUrl", video)

    def test_down_answers_503_for_data_only(self):
        self.control(down=True)
        self.assertEqual(self.get("/v1/catalog.json")[0], 503)
        self.assertEqual(self.get("/media/sample-1/live/master.m3u8")[0], 200)
        self.assertEqual(self.control(down=False)[0], 200)
        self.assertEqual(self.get("/v1/catalog.json")[0], 200)

    def test_hang_never_answers_but_control_still_does(self):
        self.control(hang=True)
        with self.assertRaises(socket.timeout):
            self.get("/v1/catalog.json", timeout=1)
        self.assertEqual(self.control(hang=False)[0], 200)
        self.assertEqual(self.get("/v1/catalog.json")[0], 200)


class StreamTests(ServerCase):
    def test_master_playlist_points_at_the_media_playlist(self):
        status, response, data = self.get("/media/sample-1/live/master.m3u8")
        self.assertEqual(
            (status, response.getheader("Content-Type")),
            (200, "application/vnd.apple.mpegurl"),
        )
        self.assertIn("video.m3u8", data.decode())

    def test_live_playlist_grows_by_one_segment_after_six_seconds_and_has_no_end_tag(
        self,
    ):
        self.clock.t = NOW + 3
        first = self.playlist("sample-1")
        self.clock.t += 6
        second = self.playlist("sample-1")
        self.assertEqual(second.count("#EXTINF") - first.count("#EXTINF"), 1)
        self.assertNotIn("#EXT-X-ENDLIST", second)

    def test_a_live_stream_holds_everything_from_its_start_with_exact_six_second_stamps(
        self,
    ):
        text = self.playlist("sample-1")
        stamps = [
            render.parse(s[:-5] + "Z")
            for s in re.findall(r"PROGRAM-DATE-TIME:(\S+)", text)
        ]
        self.assertEqual(len(stamps), 300)
        self.assertEqual(stamps[0], NOW - 1800)
        self.assertEqual({b - a for a, b in zip(stamps, stamps[1:])}, {6})
        self.assertGreater(text.count("#EXT-X-DISCONTINUITY"), 20)

    def test_end_adds_the_end_tag_and_the_old_address_still_answers(self):
        self.control(end="sample-1")
        self.assertIn("#EXT-X-ENDLIST", self.playlist("sample-1"))
        self.assertNotIn("streamUrl", self.video("sample-1"))

    def test_a_recording_is_complete(self):
        recorded = next(
            v for v in self.catalog()["videos"] if v.get("state") == "ended"
        )
        folder_url = recorded["streamUrl"].split("/media/")[1].rsplit("/", 1)[0]
        _, _, data = self.get("/media/%s/video.m3u8" % folder_url)
        text = data.decode()
        self.assertIn("#EXT-X-ENDLIST", text)
        self.assertEqual(text.count("#EXTINF"), recorded["durationSeconds"] // 6)

    def test_segments_are_transport_stream_files_that_loop(self):
        _, response, first = self.get("/media/sample-1/live/0.ts")
        _, _, looped = self.get("/media/sample-1/live/10.ts")
        self.assertEqual(response.getheader("Content-Type"), "video/mp2t")
        self.assertEqual(first, looped)
        self.assertEqual(first[0], 0x47)
        self.assertEqual(first, (HERE / "media" / hls.segment_file(0)).read_bytes())

    def test_drop_fails_one_stream_and_restore_brings_it_back(self):
        self.control(drop="sample-1")
        for path in ("master.m3u8", "video.m3u8", "3.ts"):
            self.assertEqual(self.get("/media/sample-1/live/" + path)[0], 503, path)
        self.assertEqual(self.get("/media/sample-3/replay/master.m3u8")[0], 200)
        self.assertEqual(self.video("sample-1")["state"], "live")
        self.control(restore="sample-1")
        self.assertEqual(self.get("/media/sample-1/live/video.m3u8")[0], 200)

    def test_breakstream_answers_404(self):
        self.control(breakstream="sample-1")
        self.assertEqual(self.get("/media/sample-1/live/master.m3u8")[0], 404)

    def test_redirect_sends_the_playlist_to_localhost_once(self):
        self.control(redirect="sample-1")
        status, response, _ = self.get("/media/sample-1/live/master.m3u8")
        self.assertEqual(status, 302)
        self.assertEqual(
            response.getheader("Location"),
            "http://localhost:%d/media/sample-1/live/master.m3u8" % self.port,
        )
        status, _, _ = self.get(
            "/media/sample-1/live/master.m3u8", host="localhost:%d" % self.port
        )
        self.assertEqual(status, 200)

    def test_pictures_and_data_do_not_depend_on_a_stream_fault(self):
        self.control(drop="sample-1")
        self.assertEqual(self.get("/v1/catalog.json")[0], 200)


class ControlRequestTests(ServerCase):
    def test_success_names_what_was_applied(self):
        status, body = self.control(golive="sample-2")
        self.assertEqual(
            (status, body["ok"], body["applied"]), (200, True, {"golive": "sample-2"})
        )

    def test_refusal_is_json_with_a_reason_the_value_and_a_next_step(self):
        status, body = self.control(golive="sample-99")
        self.assertEqual(
            (status, body["ok"], body["reason"], body["value"]),
            (400, False, "unknown-video", "sample-99"),
        )
        self.assertIn("sample-1", body["message"])
        self.assertEqual(set(body["next_step"]), {"action", "command", "docs"})

    def test_unknown_action_lists_the_actions(self):
        status, body = self.control(nope=1)
        self.assertEqual((status, body["reason"]), (400, "unknown-action"))
        self.assertIn("golive", body["choices"])

    def test_bad_bodies_are_refused(self):
        for raw, reason in (
            (b"not json", "bad-json"),
            (b"[1]", "bad-body"),
            (b"{}", "bad-body"),
        ):
            status, _, data = self.request("POST", "/control", body=raw)
            self.assertEqual((status, json.loads(data)["reason"]), (400, reason), raw)

    def test_a_refused_request_changes_nothing(self):
        status, _ = self.control(end="sample-1", golive="sample-99")
        self.assertEqual(status, 400)
        self.assertEqual(self.video("sample-1")["state"], "live")

    def test_get_control_explains_how_to_post(self):
        status, response, data = self.get("/control")
        self.assertEqual((status, response.getheader("Allow")), (405, "POST"))
        self.assertEqual(json.loads(data)["reason"], "method-not-allowed")

    def test_scenario_switches_everything(self):
        self.control(scenario="empty")
        self.assertEqual(self.catalog()["videos"], [])

    def post_raw(self, raw):
        with socket.create_connection(("127.0.0.1", self.port), timeout=5) as conn:
            conn.sendall(raw)
            data = b""
            while chunk := conn.recv(4096):
                data += chunk
        head, _, body = data.partition(b"\r\n\r\n")
        return int(head.split()[1]), json.loads(body)

    def test_next_step_is_the_same_read_only_request_unless_a_reason_has_an_inverse(
        self,
    ):
        catalog = "curl -s --max-time 5 http://127.0.0.1:%d/v1/catalog.json" % self.port
        for action, value in (
            ("golive", "sample-1"),
            ("golive", "sample-99"),
            ("end", "sample-2"),
            ("hold", None),
            ("nope", 1),
        ):
            _, body = self.control(**{action: value})
            self.assertEqual(
                body["next_step"],
                {"action": "inspect-state", "command": catalog, "docs": None},
                (action, body["reason"]),
            )
        status, _, data = self.get("/nowhere")
        self.assertEqual(json.loads(data)["next_step"]["command"], catalog)

    def test_a_down_server_and_a_dropped_stream_suggest_their_own_undo(self):
        post = "curl -s --max-time 5 -X POST http://127.0.0.1:%d/control -d '%s'"
        self.control(down=True)
        _, _, data = self.get("/v1/catalog.json")
        self.assertEqual(
            json.loads(data)["next_step"],
            {
                "action": "send-control",
                "command": post % (self.port, '{"down":"off"}'),
                "docs": None,
            },
        )
        self.control(down=False)
        self.control(drop="sample-1")
        _, _, data = self.get("/media/sample-1/live/video.m3u8")
        self.assertEqual(
            json.loads(data)["next_step"]["command"],
            post % (self.port, '{"restore":"sample-1"}'),
        )

    def test_a_failed_request_names_its_action_and_says_nothing_was_applied(self):
        _, body = self.control(end="sample-1", golive="sample-99")
        self.assertEqual((body["action"], body["applied"]), ("golive", {}))
        self.assertEqual(body["value"], "sample-99")

    def test_a_null_value_still_appears_in_the_error(self):
        _, body = self.control(slip=None)
        self.assertEqual((body["reason"], body["value"]), ("bad-value", None))
        self.assertIn("value", body)

    def test_bad_json_shows_the_start_of_the_body_and_where_it_broke(self):
        status, _, data = self.request("POST", "/control", body=b'{"golive": ')
        body = json.loads(data)
        self.assertEqual((status, body["reason"]), (400, "bad-json"))
        self.assertEqual(body["value"], '{"golive": ')
        self.assertIn("column", body["message"])

    def test_an_empty_body_has_its_own_reason(self):
        status, _, data = self.request("POST", "/control", body=b"")
        self.assertEqual((status, json.loads(data)["reason"]), (400, "empty-body"))

    def test_a_body_over_the_limit_is_refused_with_its_length(self):
        status, _, data = self.request("POST", "/control", body=b" " * 70_000)
        body = json.loads(data)
        self.assertEqual(
            (status, body["reason"], body["value"]), (413, "body-too-large", 70_000)
        )

    def test_a_bad_content_length_is_refused_not_dropped(self):
        for header in (b"abc", b"-5"):
            status, body = self.post_raw(
                b"POST /control HTTP/1.0\r\nContent-Length: " + header + b"\r\n\r\n"
            )
            self.assertEqual((status, body["reason"]), (400, "bad-length"), header)

    def test_a_post_from_a_web_page_is_refused_and_changes_nothing(self):
        conn = http.client.HTTPConnection("127.0.0.1", self.port, timeout=5)
        conn.request(
            "POST",
            "/control",
            body='{"golive":"sample-2"}',
            headers={"Origin": "http://example.com"},
        )
        response = conn.getresponse()
        body = json.loads(response.read())
        conn.close()
        self.assertEqual((response.status, body["reason"]), (403, "web-page-origin"))
        self.assertEqual(self.video("sample-2")["state"], "upcoming")

    def test_a_garbled_request_line_still_gets_its_400(self):
        for raw in (
            b"GET / HTTP/x.y\r\n\r\n",
            b"GET " + b"x" * 70_000 + b" HTTP/1.0\r\n\r\n",
        ):
            with socket.create_connection(("127.0.0.1", self.port), timeout=5) as conn:
                conn.sendall(raw)
                reply = b""
                while chunk := conn.recv(4096):
                    reply += chunk
            self.assertRegex(reply, rb"\b4(00|14)\b", raw[:20])

    def test_a_control_error_says_whether_the_data_files_are_frozen_down_or_hung(self):
        _, body = self.control(golive="sample-99")
        self.assertEqual(
            (body["frozen"], body["down"], body["hang"]), (False, False, False)
        )
        self.control(freeze="on", down="on", hang="on")
        _, body = self.control(golive="sample-99")
        self.assertEqual(
            (body["frozen"], body["down"], body["hang"]), (True, True, True)
        )
        self.assertIn("freeze is on", body["message"].lower())

    def test_the_example_in_a_body_message_changes_nothing(self):
        self.control(golive="sample-2")
        status, _, _ = self.request("POST", "/control", body=server.BODY_EXAMPLE)
        self.assertEqual(status, 200)
        self.assertEqual(self.video("sample-2")["state"], "live")

    def test_other_methods_get_a_json_405_with_the_allowed_ones(self):
        for method in ("PUT", "DELETE", "PATCH"):
            status, response, data = self.request(method, "/control")
            self.assertEqual(
                (status, response.getheader("Allow"), json.loads(data)["reason"]),
                (405, "POST", "method-not-allowed"),
                method,
            )
        status, response, data = self.request("POST", "/v1/catalog.json", body=b"{}")
        self.assertEqual((status, response.getheader("Allow")), (405, "GET, HEAD"))
        self.assertEqual(self.request("PUT", "/nowhere")[0], 404)

    def test_not_found_says_what_is_served(self):
        _, _, data = self.get("/")
        message = json.loads(data)["message"]
        for path in ("/v1/", "/media/", "/control"):
            self.assertIn(path, message)

    def test_the_log_says_what_each_request_changed(self):
        self.control(golive="sample-2")
        self.control(golive="sample-1")
        self.get("/nowhere")
        lines = sys.stderr.getvalue().splitlines()
        self.assertIn('POST /control golive="sample-2" -> 200', lines)
        self.assertIn('POST /control golive="sample-1" -> 409 already-live', lines)
        self.assertIn("GET /nowhere -> 404 not-found", lines)


class StreamsFileTests(unittest.TestCase):
    def test_streams_file_is_read_as_titles_and_addresses(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "streams.json"
            path.write_text(
                json.dumps(
                    [{"t": "One", "u": "https://example.test/a.m3u8", "id": "x"}]
                )
            )
            self.assertEqual(
                devserver.load_streams(str(path)),
                [("One", "https://example.test/a.m3u8")],
            )

    def test_streams_errors_say_what_is_wrong_without_class_names(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "streams.json"
            cases = (
                (None, "no such file"),
                ("{nope", "line 1"),
                ("[]", "non-empty"),
                ('[{"t": "x", "u": "https://example.test/a"}, {"t": "y"}]', "entry 2"),
                ('[{"t": "x", "u": ""}]', "entry 1"),
                ('[{"t": "x", "u": "ftp://example.test/a"}]', "http"),
            )
            for text, expected in cases:
                if text is not None:
                    path.write_text(text)
                with self.assertRaises(devserver.UsageError) as caught:
                    devserver.load_streams(str(path))
                message = str(caught.exception)
                self.assertIn(expected, message, text)
                self.assertNotIn("Error", message, text)
            with self.assertRaises(devserver.UsageError) as caught:
                devserver.load_streams(folder)
            self.assertIn("folder", str(caught.exception))

    def test_a_bad_streams_file_is_refused_without_echoing_it(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "streams.json"
            for text in (
                "nope",
                "{}",
                "[]",
                '[{"t": "x"}]',
                '[{"t": 1, "u": "secret-address"}]',
            ):
                path.write_text(text)
                with self.assertRaises(devserver.UsageError) as caught:
                    devserver.load_streams(str(path))
                self.assertNotIn("secret-address", str(caught.exception))


def jpeg_size(path):
    data = path.read_bytes()
    at = 2
    while at + 9 < len(data):
        marker, length = data[at + 1], int.from_bytes(data[at + 2 : at + 4], "big")
        if 0xC0 <= marker <= 0xCF and marker not in (0xC4, 0xC8, 0xCC):
            return (
                int.from_bytes(data[at + 7 : at + 9], "big"),
                int.from_bytes(data[at + 5 : at + 7], "big"),
            )
        at += 2 + length
    raise AssertionError("no frame header in %s" % path)


class MediaFileTests(unittest.TestCase):
    def test_pictures_meet_the_contract_sizes(self):
        wide_width, wide_height = jpeg_size(HERE / "media" / "wide.jpg")
        self.assertGreaterEqual((wide_width, wide_height), (1920, 1080))
        self.assertEqual(wide_width * 9, wide_height * 16)
        self.assertEqual(jpeg_size(HERE / "media" / "small.jpg"), (640, 360))

    def test_ten_segments_in_under_a_megabyte_in_all(self):
        media = HERE / "media"
        segments = [media / hls.segment_file(n) for n in range(hls.LOOP_SEGMENTS)]
        self.assertTrue(all(p.read_bytes()[0] == 0x47 for p in segments))
        self.assertLess(sum(p.stat().st_size for p in media.iterdir()), 1_000_000)


class StartupHintTests(unittest.TestCase):
    def test_the_example_request_only_names_a_video_that_exists(self):
        self.assertEqual(
            devserver.example_body(scenarios.build("one-live", NOW)),
            '{"golive":"sample-2"}',
        )
        self.assertEqual(
            devserver.example_body(scenarios.build("empty", NOW)),
            '{"scenario":"one-live"}',
        )


class UsageTextTests(unittest.TestCase):
    def test_every_action_has_a_line_of_help(self):
        self.assertEqual(sorted(controls.USAGE), sorted(controls.ACTIONS))


def run(*args):
    return subprocess.run(
        [sys.executable, "-B", SCRIPT, *args],
        capture_output=True,
        text=True,
        timeout=60,
    )


class CommandLineTests(unittest.TestCase):
    def test_write_lays_out_the_scenario_with_example_addresses(self):
        with tempfile.TemporaryDirectory() as folder:
            target = Path(folder) / "out"
            result = run("--scenario", "extras", "--write", str(target))
            self.assertEqual(result.returncode, 0, result.stderr)
            catalog = json.loads((target / "catalog.json").read_text())
            self.assertTrue(
                all(
                    v["images"]["wide"].startswith("https://catalog.example/v1/")
                    for v in catalog["videos"]
                )
            )
            self.assertTrue((target / "videos" / "sample-1" / "moments.json").is_file())
            self.assertTrue(
                (target / "videos" / "sample-1" / "captions" / "master.m3u8").is_file()
            )
            self.assertIn("wrote", result.stdout)

    def test_write_every_scenario_passes_the_required_field_check(self):
        for name in scenarios.SCENARIOS:
            with tempfile.TemporaryDirectory() as folder:
                self.assertEqual(
                    run("--scenario", name, "--write", folder).returncode, 0, name
                )
                files = {}
                for path in Path(folder).rglob("*"):
                    if path.is_file():
                        text = path.read_text()
                        files[path.relative_to(folder).as_posix()] = (
                            json.loads(text) if path.suffix == ".json" else text
                        )
                self.assertEqual(problems(files), [], name)

    def test_write_refuses_a_folder_that_has_files(self):
        with tempfile.TemporaryDirectory() as folder:
            (Path(folder) / "old.txt").write_text("x")
            result = run("--write", folder)
            self.assertEqual(result.returncode, 1)
            self.assertIn("not empty", result.stderr)

    def test_write_and_streams_cannot_be_combined(self):
        result = run("--write", "somewhere", "--streams", "streams.json")
        self.assertEqual(result.returncode, 2)
        self.assertIn("--streams", result.stderr)

    def test_an_unknown_scenario_lists_the_choices(self):
        result = run("--scenario", "nope")
        self.assertEqual(result.returncode, 2)
        self.assertIn("one-live", result.stderr)

    def test_a_port_in_use_says_so_and_names_the_flag(self):
        with socket.socket() as taken:
            taken.bind(("127.0.0.1", 0))
            taken.listen(1)
            result = run("--port", str(taken.getsockname()[1]))
        self.assertEqual(result.returncode, 1)
        self.assertIn("--port", result.stderr)

    def test_a_port_out_of_range_is_refused_without_a_traceback(self):
        for port in ("70000", "0", "-1", "http"):
            result = run("--port", port)
            self.assertEqual(result.returncode, 2, port)
            self.assertIn("--port", result.stderr)
            self.assertNotIn("Traceback", result.stderr)

    def test_write_to_a_file_or_an_unwritable_place_is_refused(self):
        with tempfile.TemporaryDirectory() as folder:
            plain = Path(folder) / "file"
            plain.write_text("x")
            for target in (plain, plain / "sub"):
                result = run("--write", str(target))
                self.assertEqual(result.returncode, 1, target)
                self.assertIn("cannot write", result.stderr)
                self.assertNotIn("Traceback", result.stderr)

    def test_a_bad_bind_address_does_not_blame_the_port(self):
        result = run("--bind", "999.1.1.1")
        self.assertEqual(result.returncode, 1)
        self.assertIn("--bind", result.stderr)
        self.assertNotIn("--port", result.stderr)

    def test_help_says_what_write_and_the_refresh_interval_mean(self):
        out = run("--help").stdout
        self.assertIn("placeholder", out)
        self.assertIn("refresh every 10 s", out)
        self.assertIn("every scenario but empty", out)

    def test_help_lists_the_actions_and_the_scenarios(self):
        result = run("--help")
        self.assertEqual(result.returncode, 0)
        for word in (
            "golive",
            "advance",
            "launchfile",
            "one-live",
            "large",
            "years",
            "two-lists",
            "--streams",
            "--write",
        ):
            self.assertIn(word, result.stdout)


if __name__ == "__main__":
    unittest.main()
