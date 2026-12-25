import sys

sys.dont_write_bytecode = True

import json
import socket
import subprocess
import tempfile
import unittest
from pathlib import Path

import controls
import devserver
import hls
import scenarios
from support_scenarios import problems
from support_server import HERE
from test_scenarios import NOW

SCRIPT = str(HERE / "devserver.py")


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
