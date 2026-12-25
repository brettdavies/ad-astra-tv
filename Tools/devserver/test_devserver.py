import sys

sys.dont_write_bytecode = True

import json
import re
import socket
import unittest

import hls
import render
from support_scenarios import problems
from support_server import HERE, ServerCase
from test_scenarios import NOW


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


if __name__ == "__main__":
    unittest.main()
