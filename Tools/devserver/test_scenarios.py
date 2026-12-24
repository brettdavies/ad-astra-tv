import sys

sys.dont_write_bytecode = True

import copy
import json
import unittest
import uuid

import render
import scenarios

NOW = 1_800_000_000
URLS = render.Urls(api="https://catalog.example/v1", media="https://video.example")
REQUIRED_VIDEO = ("id", "kind", "title", "description", "date", "images")
REQUIRED_IMAGES = ("wide", "small")
REQUIRED_LAUNCH_ENTRY = ("id", "title", "url")
REQUIRED_EVENT = ("kind", "title", "at")
REQUIRED_MOMENT = ("title", "at")
REQUIRED_MOMENTS_FILE = ("schemaVersion", "videoId", "moments")


def build(name, now=NOW):
    state = scenarios.build(name, now)
    return state, render.files(state, now, URLS)


def problems(files):
    """Required fields and cross-file references, standing in for the checker."""
    found = []
    catalog = files["catalog.json"]
    for key in ("schemaVersion", "generatedAt", "refreshSeconds", "videos", "launches"):
        if key not in catalog:
            found.append("catalog lacks " + key)
    ids = [v["id"] for v in catalog["videos"]]
    if len(ids) != len(set(ids)):
        found.append("duplicate video id")
    listed = {entry["id"] for entry in catalog["launches"]}
    for entry in catalog["launches"]:
        found += [
            "launch entry lacks " + k for k in REQUIRED_LAUNCH_ENTRY if k not in entry
        ]
        if "launches/%s.json" % entry["id"] not in files:
            found.append("no file for launch " + entry["id"])
    for v in catalog["videos"]:
        where = "video " + v["id"]
        found += [where + " lacks " + k for k in REQUIRED_VIDEO if k not in v]
        found += [
            where + " images lack " + k
            for k in REQUIRED_IMAGES
            if k not in v.get("images", {})
        ]
        short = v.get("shortTitle")
        if len(v["title"]) > 80 or (short and len(short) >= len(v["title"])):
            found.append(where + " title lengths")
        if v.get("launchId", None) not in listed | {None}:
            found.append(where + " names an unlisted launch")
        state = v.get("state")
        if v["kind"] == "posted-video":
            ok = state is None and "streamUrl" in v and "durationSeconds" in v
        elif state == "upcoming":
            ok = "streamUrl" not in v and "durationSeconds" not in v
        elif state == "live":
            ok = "streamUrl" in v and "durationSeconds" not in v
        else:
            ok = state == "ended" and ("streamUrl" in v) == ("durationSeconds" in v)
        if not ok:
            found.append(where + " has fields that do not fit its state")
        if state != "upcoming" and v["date"] > catalog["generatedAt"]:
            found.append(where + " starts after generatedAt")
        for key in ("momentsUrl", "captionedStreamUrl"):
            if key in v:
                tail = "videos/%s/%s" % (
                    v["id"],
                    "moments.json" if key == "momentsUrl" else "captions/master.m3u8",
                )
                if tail not in files or not v[key].endswith("/v1/" + tail):
                    found.append(where + " " + key + " has no file")
    for path, doc in files.items():
        if path.startswith("launches/"):
            found += launch_problems(path, doc)
        if path.endswith("/moments.json"):
            found += moments_problems(path, doc)
    return found


def launch_problems(path, doc):
    found = []
    for key in ("schemaVersion", "id", "generatedAt", "refreshSeconds", "status"):
        if key not in doc:
            found.append(path + " lacks " + key)
    status = doc.get("status")
    if status == "scheduled" and not {"plannedLiftoffAt", "clockCheckedAt"} <= set(doc):
        found.append(path + " scheduled without a time")
    if status == "holding" and "clockCheckedAt" not in doc:
        found.append(path + " holding without clockCheckedAt")
    if status == "scrubbed" and ("plannedLiftoffAt" in doc or "liftoffAt" in doc):
        found.append(path + " scrubbed with a time")
    if status == "lifted-off" and "liftoffAt" not in doc:
        found.append(path + " lifted off without liftoffAt")
    if status != "lifted-off" and "liftoffAt" in doc:
        found.append(path + " has liftoffAt before liftoff")
    for event in doc.get("events", []):
        found += [path + " event lacks " + k for k in REQUIRED_EVENT if k not in event]
    ats = [e["at"] for e in doc.get("events", []) if "at" in e]
    if ats != sorted(ats):
        found.append(path + " events out of order")
    if status != "lifted-off" and any(
        e.get("confirmed") for e in doc.get("events", [])
    ):
        found.append(path + " confirmed before liftoff")
    return found


def moments_problems(path, doc):
    found = [path + " lacks " + k for k in REQUIRED_MOMENTS_FILE if k not in doc]
    for moment in doc.get("moments", []):
        found += [
            path + " moment lacks " + k for k in REQUIRED_MOMENT if k not in moment
        ]
    return found


def videos_in(files):
    return {v["id"]: v for v in files["catalog.json"]["videos"]}


class EveryScenarioTests(unittest.TestCase):
    def test_the_eighteen_scenarios_exist(self):
        self.assertEqual(
            sorted(scenarios.SCENARIOS),
            sorted(
                "nothing-live one-live two-live five-live hold scrub day-only slip "
                "past-launch extras short-title long-titles large years two-lists "
                "empty outcomes landings".split()
            ),
        )

    def test_each_scenario_has_the_required_fields(self):
        for name in scenarios.SCENARIOS:
            with self.subTest(name):
                self.assertEqual(problems(build(name)[1]), [])

    def test_every_scenario_but_empty_has_the_spare_upcoming_broadcast(self):
        for name in scenarios.SCENARIOS:
            with self.subTest(name):
                videos = videos_in(build(name)[1])
                if name == "empty":
                    self.assertEqual(videos, {})
                else:
                    self.assertEqual(videos["sample-2"]["state"], "upcoming")

    def test_durations_are_whole_segments(self):
        for name in scenarios.SCENARIOS:
            for v in videos_in(build(name)[1]).values():
                self.assertEqual(v.get("durationSeconds", 6) % 6, 0, (name, v["id"]))

    def test_every_title_is_a_made_up_sample_name(self):
        for name in scenarios.SCENARIOS:
            files = build(name)[1]
            catalog = files["catalog.json"]
            for item in catalog["videos"]:
                self.assertTrue(item["title"].startswith("Sample "), (name, item["id"]))
            for item in catalog["launches"]:
                self.assertTrue(item["title"].startswith("Sample "), (name, item["id"]))

    def test_the_same_scenario_renders_the_same_files_at_the_same_time(self):
        self.assertEqual(build("one-live")[1], build("one-live")[1])


class ContentTests(unittest.TestCase):
    def test_nothing_live_holds_25_finished_and_a_countdown_in_ten_minutes(self):
        _, files = build("nothing-live")
        videos = videos_in(files)
        finished = [
            v
            for v in videos.values()
            if v.get("state") == "ended" or v["kind"] == "posted-video"
        ]
        self.assertEqual(len(finished), 25)
        self.assertEqual(
            [v["id"] for v in videos.values() if v.get("state") == "live"], []
        )
        ahead = files["launches/%s.json" % videos["sample-2"]["launchId"]]
        self.assertEqual(ahead["status"], "scheduled")
        self.assertEqual(ahead["plannedLiftoffAt"], render.iso(NOW + 600))

    def test_one_live_has_a_broadcast_that_lifted_off_ten_minutes_ago(self):
        state, files = build("one-live")
        videos = videos_in(files)
        live = [v for v in videos.values() if v.get("state") == "live"]
        self.assertEqual(len(live), 1)
        self.assertEqual(live[0]["date"], render.iso(NOW - 1800))
        launch = files["launches/%s.json" % live[0]["launchId"]]
        self.assertEqual(
            (launch["status"], launch["liftoffAt"]),
            ("lifted-off", render.iso(NOW - 600)),
        )
        events = [
            (e["kind"], e["at"], e.get("confirmed", False)) for e in launch["events"]
        ]
        self.assertEqual(
            events,
            [
                ("stage-separation", 180, False),
                ("land-catch", 360, True),
                ("land-catch", 480, False),
                ("deploy", 720, False),
            ],
        )
        finished = [
            v for v in videos.values() if v.get("state") not in ("live", "upcoming")
        ]
        self.assertEqual(len(finished), 12)
        self.assertEqual(len({e["title"] for e in launch["events"]}), 4)

    def test_two_and_five_live(self):
        for name, count in (("two-live", 2), ("five-live", 5)):
            videos = videos_in(build(name)[1]).values()
            self.assertEqual(
                len([v for v in videos if v.get("state") == "live"]), count, name
            )

    def test_past_launch_has_four_launches_each_with_one_confirmed_landing(self):
        _, files = build("past-launch")
        launches = [doc for path, doc in files.items() if path.startswith("launches/")]
        self.assertEqual(len(launches), 4)
        for doc in launches:
            self.assertEqual(doc["status"], "lifted-off")
            self.assertEqual(
                sum(
                    1
                    for e in doc["events"]
                    if e["kind"] == "land-catch" and e.get("confirmed")
                ),
                1,
            )
            self.assertFalse(
                [
                    e
                    for e in doc["events"]
                    if e["kind"] in ("stage-separation", "deploy")
                ]
            )
        videos = [v for v in videos_in(files).values() if "launchId" in v]
        self.assertEqual(max(v["durationSeconds"] for v in videos), 86_400)
        offsets = {
            render.parse(doc["liftoffAt"]) - render.parse(v["date"])
            for doc in launches
            for v in videos
            if v["launchId"] == doc["id"]
        }
        self.assertEqual(len(offsets), 4)

    def test_countdown_scenarios(self):
        expected = {
            "hold": ("holding", True, "minute"),
            "scrub": ("scrubbed", False, None),
            "slip": ("scheduled", True, "minute"),
            "day-only": ("scheduled", True, "day"),
        }
        for name, (status, planned, precision) in expected.items():
            _, files = build(name)
            doc = files["launches/%s.json" % videos_in(files)["sample-2"]["launchId"]]
            self.assertEqual(doc["status"], status, name)
            self.assertEqual("plannedLiftoffAt" in doc, planned, name)
            self.assertEqual(doc.get("plannedPrecision"), precision, name)

    def test_long_titles_has_twelve_videos_one_live_and_80_character_titles(self):
        videos = [
            v
            for v in videos_in(build("long-titles")[1]).values()
            if v["state"] != "upcoming"
        ]
        self.assertEqual(len(videos), 12)
        self.assertEqual([v["state"] for v in videos].count("live"), 1)
        self.assertEqual({len(v["title"]) for v in videos}, {80})

    def test_short_title_has_short_titles_that_are_shorter(self):
        videos = videos_in(build("short-title")[1]).values()
        short = [v for v in videos if "shortTitle" in v]
        self.assertTrue(short)
        self.assertTrue(
            all(len(v["shortTitle"]) <= 24 < len(v["title"]) for v in short)
        )

    def test_large_has_300_finished_videos(self):
        videos = videos_in(build("large")[1]).values()
        self.assertEqual(len([v for v in videos if v.get("state") != "upcoming"]), 300)

    def test_years_has_600_finished_videos_480_of_them_with_a_launch(self):
        _, files = build("years")
        catalog = files["catalog.json"]
        finished = [v for v in catalog["videos"] if v.get("state") != "upcoming"]
        self.assertEqual(len(finished), 600)
        self.assertEqual([v["kind"] for v in finished].count("posted-video"), 120)
        flights = [v for v in finished if "launchId" in v]
        self.assertEqual(len(flights), 480)
        self.assertEqual(
            {v["launchId"] for v in flights}, {e["id"] for e in catalog["launches"]}
        )
        self.assertEqual(len(catalog["launches"]), 480)
        ids = [v["id"] for v in catalog["videos"]]
        self.assertIn("sample-1", ids)
        self.assertIn("sample-601", ids)
        films = [v["id"] for v in finished if v["kind"] == "posted-video"]
        self.assertEqual(films[:3], ["sample-6", "sample-11", "sample-16"])

    def test_years_spans_forty_months_newest_first_inside_the_size_limit(self):
        _, files = build("years")
        catalog = files["catalog.json"]
        finished = [v for v in catalog["videos"] if v.get("state") != "upcoming"]
        dates = [v["date"] for v in finished]
        self.assertEqual(dates, sorted(dates, reverse=True))
        self.assertGreaterEqual(len({d[:7] for d in dates}), 39)
        served = json.dumps(catalog, indent=2) + "\n"
        self.assertLess(len(served.encode()), 1_000_000)

    def test_extras_has_moments_and_captions(self):
        _, files = build("extras")
        self.assertTrue([p for p in files if p.endswith("/moments.json")])
        captions = [p for p in files if "/captions/" in p]
        self.assertEqual(
            {p.rsplit("/", 1)[1] for p in captions},
            {"en.m3u8", "en.vtt", "master.m3u8"},
        )
        self.assertIn(
            "X-TIMESTAMP-MAP=", next(files[p] for p in captions if p.endswith(".vtt"))
        )

    def test_the_manifest_asks_to_be_read_every_ten_seconds(self):
        self.assertEqual(build("one-live")[1]["catalog.json"]["refreshSeconds"], 10)


class TwoListsTests(unittest.TestCase):
    DAY = 86_400

    def lists(self, now=NOW):
        _, files = build("two-lists", now)
        names = [p for p in files if p.startswith("history/")]
        self.assertEqual(len(names), 1)
        return files["catalog.json"], files[names[0]], names[0]

    def test_every_video_and_launch_of_years_is_in_at_least_one_list(self):
        years = build("years")[1]["catalog.json"]
        fast, history, _ = self.lists()
        for kind in ("videos", "launches"):
            held = {e["id"] for e in fast[kind]} | {e["id"] for e in history[kind]}
            self.assertEqual(held, {e["id"] for e in years[kind]}, kind)

    def test_each_list_holds_the_launch_of_every_video_in_it(self):
        for doc in self.lists()[:2]:
            launches = {e["id"] for e in doc["launches"]}
            named = {v["launchId"] for v in doc["videos"] if "launchId" in v}
            self.assertLessEqual(named, launches)

    def test_the_manifest_holds_what_is_live_recent_and_the_newest_twenty(self):
        years = build("years")[1]["catalog.json"]["videos"]
        fast, history, _ = self.lists()
        held = {v["id"] for v in fast["videos"]}
        cutoff = render.iso(NOW - 14 * self.DAY)
        finished = [v for v in years if v.get("state") != "upcoming"]
        recent = {v["id"] for v in finished if v["date"] >= cutoff}
        newest = [v["id"] for v in finished if v["kind"] == "broadcast"][:20]
        self.assertLessEqual(recent | set(newest) | {"sample-2"}, held)
        self.assertNotIn("sample-601", held)
        self.assertEqual(len(history["videos"]), 600)
        self.assertNotIn("sample-2", {v["id"] for v in history["videos"]})

    def test_the_manifest_names_the_history_and_the_history_names_none(self):
        fast, history, path = self.lists()
        self.assertEqual(fast["history"], URLS.api + "/" + path)
        self.assertNotIn("history", history)
        self.assertEqual(history["launches"][0]["url"].split("/")[-2], "launches")

    def test_the_name_is_a_version_4_uuid_that_stays_until_the_content_changes(self):
        _, _, path = self.lists()
        stem = path[len("history/") : -len(".json")]
        self.assertEqual(str(uuid.UUID(stem)), stem)
        self.assertEqual(uuid.UUID(stem).version, 4)
        state = scenarios.build("two-lists", NOW)
        later = render.files(state, NOW + 3 * self.DAY, URLS)
        self.assertEqual([p for p in later if p.startswith("history/")], [path])
        state.videos[0].title += " Again"
        changed = [p for p in render.files(state, NOW, URLS) if p.startswith("history/")]
        self.assertNotEqual(changed, [path])

    def test_the_server_answers_the_published_name_and_no_other(self):
        state = scenarios.build("two-lists", NOW)
        _, history, path = self.lists()
        self.assertEqual(render.document(state, path, NOW, URLS), history)
        self.assertIsNone(render.document(state, "history/" + "0" * 36 + ".json", NOW, URLS))
        plain = scenarios.build("years", NOW)
        self.assertIsNone(render.document(plain, path, NOW, URLS))

    def test_the_manifest_stays_under_sixty_kilobytes_and_years_is_unchanged(self):
        fast = self.lists()[0]
        self.assertLess(len((json.dumps(fast, indent=2) + "\n").encode()), 60_000)
        files = build("years")[1]
        self.assertNotIn("history", files["catalog.json"])
        self.assertFalse([p for p in files if p.startswith("history/")])


class StreamsFileTests(unittest.TestCase):
    def test_streams_replace_titles_and_addresses_in_order(self):
        state = scenarios.build(
            "two-live",
            NOW,
            [
                ("First", "https://example.test/a.m3u8"),
                ("Second", "https://example.test/b.m3u8"),
            ],
        )
        videos = [
            v
            for v in render.files(state, NOW, URLS)["catalog.json"]["videos"]
            if v.get("state") == "live"
        ]
        self.assertEqual(
            [(v["title"], v["streamUrl"]) for v in videos],
            [
                ("First", "https://example.test/a.m3u8"),
                ("Second", "https://example.test/b.m3u8"),
            ],
        )


if __name__ == "__main__":
    unittest.main()


class FieldCheckTests(unittest.TestCase):
    def broken(self, name, change):
        files = copy.deepcopy(build(name)[1])
        change(files)
        return problems(files)

    def test_a_missing_nested_field_is_found(self):
        def small_image(files):
            del files["catalog.json"]["videos"][0]["images"]["small"]

        def launch_url(files):
            del files["catalog.json"]["launches"][0]["url"]

        def event_time(files):
            doc = next(d for p, d in files.items() if p.startswith("launches/"))
            del doc["events"][0]["at"]

        def moment_title(files):
            doc = next(d for p, d in files.items() if p.endswith("moments.json"))
            del doc["moments"][0]["title"]

        def moments_video(files):
            doc = next(d for p, d in files.items() if p.endswith("moments.json"))
            del doc["videoId"]

        cases = (
            ("one-live", small_image),
            ("one-live", launch_url),
            ("one-live", event_time),
            ("extras", moment_title),
            ("extras", moments_video),
        )
        for name, change in cases:
            with self.subTest(change.__name__):
                self.assertNotEqual(self.broken(name, change), [])
