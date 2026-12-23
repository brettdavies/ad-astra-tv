import sys

sys.dont_write_bytecode = True

import re
import unittest
from datetime import datetime, timezone

import hls

START = 1_800_000_000


def entries(text):
    """Each segment as (program date time or None, discontinuity?, uri)."""
    out, date, gap = [], None, False
    for line in text.splitlines():
        if line.startswith("#EXT-X-PROGRAM-DATE-TIME:"):
            date = line.split(":", 1)[1]
        elif line == "#EXT-X-DISCONTINUITY":
            gap = True
        elif line and not line.startswith("#"):
            out.append((date, gap, line))
            date, gap = None, False
    return out


def epoch(stamp):
    parsed = datetime.strptime(stamp, "%Y-%m-%dT%H:%M:%S.%fZ")
    return parsed.replace(tzinfo=timezone.utc).timestamp()


class StampTests(unittest.TestCase):
    def test_stamp_has_milliseconds_and_z(self):
        self.assertEqual(hls.stamp(0), "1970-01-01T00:00:00.000Z")
        self.assertRegex(hls.stamp(START), r"^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.000Z$")


class LivePlaylistTests(unittest.TestCase):
    def test_count_grows_by_one_every_six_seconds(self):
        counts = [
            hls.live_count(START, START + s, None) for s in (60, 65.9, 66, 71.9, 72)
        ]
        self.assertEqual(counts, [10, 10, 11, 11, 12])

    def test_count_never_drops_below_three(self):
        self.assertEqual(hls.live_count(START, START, None), 3)

    def test_ended_count_stops_growing(self):
        self.assertEqual(hls.live_count(START, START + 600, START + 120), 20)

    def test_live_playlist_has_no_end_tag(self):
        text = hls.media_playlist(START, 10, ended=False, kind="EVENT")
        self.assertNotIn("#EXT-X-ENDLIST", text)
        self.assertIn("#EXT-X-PLAYLIST-TYPE:EVENT", text)

    def test_ended_playlist_has_an_end_tag(self):
        text = hls.media_playlist(START, 10, ended=True, kind="EVENT")
        self.assertIn("#EXT-X-ENDLIST", text)

    def test_playlist_grows_by_one_segment_after_six_seconds(self):
        before = hls.media_playlist(
            START, hls.live_count(START, START + 60, None), False, "EVENT"
        )
        after = hls.media_playlist(
            START, hls.live_count(START, START + 66, None), False, "EVENT"
        )
        self.assertEqual(len(entries(after)) - len(entries(before)), 1)


class TimeStampTests(unittest.TestCase):
    def test_every_segment_has_a_stamp_exactly_six_seconds_apart_across_loops(self):
        items = entries(hls.media_playlist(START, 35, ended=True, kind="EVENT"))
        stamps = [epoch(date) for date, _, _ in items]
        self.assertTrue(all(date for date, _, _ in items))
        self.assertEqual(stamps[0], START)
        self.assertEqual({b - a for a, b in zip(stamps, stamps[1:])}, {6.0})

    def test_discontinuity_marks_each_loop_and_nothing_else(self):
        items = entries(hls.media_playlist(START, 35, ended=True, kind="EVENT"))
        marked = [i for i, (_, gap, _) in enumerate(items) if gap]
        self.assertEqual(marked, [10, 20, 30])

    def test_segment_addresses_are_per_index_and_relative(self):
        items = entries(hls.media_playlist(START, 12, ended=True, kind="EVENT"))
        self.assertEqual([uri for _, _, uri in items][:3], ["0.ts", "1.ts", "2.ts"])
        self.assertEqual(items[11][2], "11.ts")
        self.assertTrue(all("/" not in uri for _, _, uri in items))

    def test_segment_files_loop_over_ten(self):
        self.assertEqual(
            [hls.segment_file(n) for n in (0, 9, 10, 25)],
            ["seg0.ts", "seg9.ts", "seg0.ts", "seg5.ts"],
        )


class RecordedPlaylistTests(unittest.TestCase):
    def test_recorded_count_follows_duration(self):
        self.assertEqual(hls.vod_count(86_400), 14_400)

    def test_recorded_playlist_is_complete(self):
        text = hls.media_playlist(START, hls.vod_count(120), ended=True, kind="VOD")
        self.assertIn("#EXT-X-PLAYLIST-TYPE:VOD", text)
        self.assertTrue(text.rstrip().endswith("#EXT-X-ENDLIST"))
        self.assertEqual(len(entries(text)), 20)

    def test_every_segment_lasts_six_seconds(self):
        text = hls.media_playlist(START, 4, ended=True, kind="VOD")
        self.assertEqual(re.findall(r"#EXTINF:([\d.]+),", text), ["6.000"] * 4)
        self.assertIn("#EXT-X-TARGETDURATION:6", text)


class MasterPlaylistTests(unittest.TestCase):
    def test_master_points_at_the_media_playlist(self):
        text = hls.master_playlist()
        self.assertTrue(text.startswith("#EXTM3U"))
        self.assertIn("#EXT-X-STREAM-INF:", text)
        self.assertEqual(text.strip().splitlines()[-1], "video.m3u8")


if __name__ == "__main__":
    unittest.main()
