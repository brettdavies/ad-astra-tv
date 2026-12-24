import sys

sys.dont_write_bytecode = True

import unittest
from collections import Counter

import render
import scenarios
from render import parse
from test_scenarios import build

ROCKETS = {"falcon-9", "falcon-heavy", "starship"}
SITES = {"drone-ship", "land", "tower"}


def lists(files):
    names = [path for path in files if path.startswith("history/")]
    return files["catalog.json"], files[names[0]] if names else None


def fields(entries):
    return {e["id"]: (e.get("rocket"), e.get("landingSite")) for e in entries}


class YearsLaunchFields(unittest.TestCase):
    def setUp(self):
        self.entries = build("years")[1]["catalog.json"]["launches"]

    def test_the_rockets_number_461_falcon_9_19_others_and_every_value_is_known(self):
        counts = Counter(e["rocket"] for e in self.entries)
        self.assertEqual(
            counts, {"falcon-9": 461, "starship": 15, "falcon-heavy": 4}
        )
        self.assertLessEqual({e.get("landingSite") for e in self.entries} - {None}, SITES)

    def test_falcon_9_mostly_has_a_drone_ship_some_land_and_a_few_none(self):
        sites = Counter(e.get("landingSite") for e in self.entries if e["rocket"] == "falcon-9")
        self.assertGreater(sites["drone-ship"], 300)
        self.assertGreaterEqual(sites["land"], 30)
        self.assertGreaterEqual(sites[None], 5)
        self.assertLess(sites[None], 30)
        self.assertEqual(sites["tower"], 0)

    def test_falcon_heavy_is_sent_to_land_and_starship_has_a_tower_for_five_and_none_for_ten(self):
        heavy = Counter(e.get("landingSite") for e in self.entries if e["rocket"] == "falcon-heavy")
        ship = Counter(e.get("landingSite") for e in self.entries if e["rocket"] == "starship")
        self.assertEqual(heavy, {"land": 4})
        self.assertEqual(ship, {"tower": 5, None: 10})

    def test_no_starship_is_sent_to_a_drone_ship(self):
        self.assertFalse(
            [e for e in self.entries if e["rocket"] == "starship" and e.get("landingSite") == "drone-ship"]
        )

    def test_the_rarer_rockets_are_spread_over_the_whole_time(self):
        order = [e["id"] for e in self.entries]
        for rocket, count in (("starship", 15), ("falcon-heavy", 4)):
            places = [order.index(e["id"]) for e in self.entries if e["rocket"] == rocket]
            self.assertEqual(len(places), count)
            self.assertLess(min(places), len(order) // 4)
            self.assertGreater(max(places), 3 * len(order) // 4)

    def test_an_entry_without_a_value_leaves_the_key_out(self):
        for e in self.entries:
            self.assertIn("rocket", e)
            if e["rocket"] == "starship" and e.get("landingSite") is None:
                self.assertNotIn("landingSite", e)
        self.assertTrue(any("landingSite" not in e for e in self.entries))


class TwoListsLaunchFields(unittest.TestCase):
    def test_both_lists_carry_the_same_fields_for_a_launch_they_share(self):
        manifest, history = lists(build("two-lists")[1])
        shared = fields(manifest["launches"]).keys() & fields(history["launches"]).keys()
        self.assertGreater(len(shared), 0)
        self.assertTrue(all(fields(manifest["launches"])[key][0] for key in shared))
        for key in shared:
            self.assertEqual(fields(manifest["launches"])[key], fields(history["launches"])[key])

    def test_every_launch_has_its_fields_in_whichever_list_holds_it(self):
        manifest, history = lists(build("two-lists")[1])
        every = fields(manifest["launches"]) | fields(history["launches"])
        self.assertEqual(len(every), 480)
        self.assertEqual(Counter(r for r, _ in every.values()), {"falcon-9": 461, "starship": 15, "falcon-heavy": 4})

    def test_the_history_file_has_the_fields_and_matches_the_years_scenario(self):
        years = fields(build("years")[1]["catalog.json"]["launches"])
        history = fields(lists(build("two-lists")[1])[1]["launches"])
        self.assertEqual(history, years)
        self.assertEqual({rocket for rocket, _ in history.values()}, ROCKETS)

    def test_every_value_is_from_the_closed_sets(self):
        for doc in lists(build("two-lists")[1]):
            for e in doc["launches"]:
                self.assertIn(e["rocket"], ROCKETS)
                self.assertIn(e.get("landingSite", "land"), SITES)


class OutcomesScenario(unittest.TestCase):
    def setUp(self):
        self.state, self.files = build("outcomes")

    def events(self, n):
        return self.files["launches/launch-%d.json" % n]["events"]

    def shown(self, n):
        return [
            (e["title"], e["at"], e.get("outcome"), e.get("confirmed", False))
            for e in self.events(n)
        ]

    def test_the_three_flights_hold_their_events_by_time(self):
        self.assertEqual(
            self.shown(1),
            [
                ("Max Q", 68, None, False),
                ("Hot-staging", 141, None, False),
                ("Booster Catch", 400, "aborted", False),
                ("Ship Engine Cutoff", 489, None, False),
                ("Ship Catch", 3600, "lost", False),
            ],
        )
        self.assertEqual(
            self.shown(3),
            [
                ("Max Q", 68, None, False),
                ("Stage Separation", 149, None, False),
                ("Booster Landing", 503, "lost", False),
            ],
        )
        self.assertEqual(
            self.shown(4),
            [
                ("Max Q", 68, None, False),
                ("Stage Separation", 149, None, False),
                ("Booster Landing", 480, None, True),
            ],
        )

    def test_no_event_has_both_an_outcome_and_confirmed(self):
        for n in (1, 3, 4):
            for e in self.events(n):
                self.assertFalse("outcome" in e and "confirmed" in e, e)

    def test_only_a_landing_or_catch_has_an_outcome(self):
        for n in (1, 3, 4):
            for e in self.events(n):
                if "outcome" in e:
                    self.assertEqual(e["kind"], "land-catch")
                    self.assertIn(e["outcome"], ("aborted", "lost"))

    def test_each_launch_has_its_landing_site(self):
        entries = {e["id"]: e for e in self.files["catalog.json"]["launches"]}
        self.assertEqual(
            {k: v.get("landingSite") for k, v in entries.items()},
            {"launch-1": "tower", "launch-3": "drone-ship", "launch-4": "land"},
        )

    def test_liftoff_is_ten_minutes_into_each_video_which_is_long_enough_in_whole_segments(self):
        videos = {v["id"]: v for v in self.files["catalog.json"]["videos"]}
        for n in (1, 3, 4):
            video = videos["sample-%d" % n]
            launch = self.files["launches/launch-%d.json" % n]
            start = parse(video["date"])
            self.assertEqual(parse(launch["liftoffAt"]) - start, 600)
            last = max(e["at"] for e in launch["events"]) + 35
            self.assertGreaterEqual(video["durationSeconds"], 600 + last)
            self.assertEqual(video["durationSeconds"] % 6, 0)
        self.assertEqual(videos["sample-1"]["durationSeconds"], 7200)

    def test_no_other_scenario_has_an_outcome(self):
        for name in scenarios.SCENARIOS:
            if name not in ("outcomes", "landings"):
                self.assertNotIn("outcome", str(build(name)[1]), name)


def landings_of(files):
    entries = files["catalog.json"]["launches"]
    return {e["id"]: e.get("landings") for e in entries}


class LandingsScenario(unittest.TestCase):
    def setUp(self):
        self.state, self.files = build("landings")

    def test_six_flights_name_their_confirmed_landings_and_leave_the_field_out_of_none(self):
        self.assertEqual(
            landings_of(self.files),
            {
                "launch-1": ["Booster Catch", "Ship Catch"],
                "launch-3": ["Booster Catch", "Ship Catch"],
                "launch-4": ["Ship Splashdown"],
                "launch-5": ["Booster Landing"],
                "launch-6": ["Booster Landing"],
                "launch-7": ["Booster Catch", "Ship Catch"],
            },
        )

    def test_the_called_off_catch_is_in_its_launch_file_and_not_in_landings(self):
        events = self.files["launches/launch-4.json"]["events"]
        called_off = [e for e in events if e.get("outcome") == "aborted"]
        self.assertEqual([e["title"] for e in called_off], ["Booster Catch"])
        self.assertNotIn("Booster Catch", landings_of(self.files)["launch-4"])

    def test_the_titles_have_no_numbers_and_the_landing_times_differ(self):
        for launch in self.state.launches:
            for event in launch.events:
                self.assertNotRegex(event.title, r"\d")
        times = sorted(e.at for l in self.state.launches for e in l.events if e.kind == "land-catch" and e.confirmed)
        self.assertEqual(len(times), len(set(times)))

    def test_the_rocket_and_landing_site_are_set(self):
        entries = {e["id"]: (e["rocket"], e["landingSite"]) for e in self.files["catalog.json"]["launches"]}
        self.assertEqual(
            entries,
            {
                "launch-1": ("starship", "tower"),
                "launch-3": ("starship", "tower"),
                "launch-4": ("starship", "tower"),
                "launch-5": ("falcon-9", "drone-ship"),
                "launch-6": ("falcon-9", "land"),
                "launch-7": ("starship", "tower"),
            },
        )

    def test_ship_landings_come_within_the_hour_and_inside_each_video(self):
        videos = {v["id"]: v for v in self.files["catalog.json"]["videos"]}
        for n in (1, 3, 4, 5, 6, 7):
            launch = self.files["launches/launch-%d.json" % n]
            video = videos["sample-%d" % n]
            lead = parse(launch["liftoffAt"]) - parse(video["date"])
            last = max(e["at"] for e in launch["events"] if e["kind"] == "land-catch")
            self.assertLess(last, 3600)
            self.assertGreaterEqual(video["durationSeconds"], lead + last + 35)
            self.assertEqual(video["durationSeconds"] % 6, 0)

    def test_one_flight_has_a_lead_in_of_a_few_minutes(self):
        videos = {v["id"]: v for v in self.files["catalog.json"]["videos"]}
        leads = {
            n: parse(self.files["launches/launch-%d.json" % n]["liftoffAt"]) - parse(videos["sample-%d" % n]["date"])
            for n in (1, 3, 4, 5, 6, 7)
        }
        self.assertEqual([n for n, lead in leads.items() if lead < 600], [3])

    def test_only_the_last_flight_is_from_the_year_before_the_others(self):
        years = {v["id"]: int(v["date"][:4]) for v in self.files["catalog.json"]["videos"] if v["id"] != "sample-2"}
        newest = max(years.values())
        self.assertEqual({n for n, year in years.items() if year != newest}, {"sample-7"})

    def test_the_catalog_agrees_with_the_launch_files(self):
        for entry in self.files["catalog.json"]["launches"]:
            events = self.files["launches/%s.json" % entry["id"]].get("events", [])
            right = [
                e["title"]
                for e in events
                if e["kind"] == "land-catch" and e.get("confirmed") and e.get("atSignedOff")
            ]
            self.assertEqual(entry.get("landings", []), right, entry["id"])


class LandingsInOtherScenarios(unittest.TestCase):
    def test_a_live_broadcast_has_none_although_its_launch_file_confirms_a_landing(self):
        files = build("one-live")[1]
        live = files["launches/launch-1.json"]
        self.assertTrue(any(e.get("confirmed") for e in live["events"]))
        for entry in files["catalog.json"]["launches"]:
            self.assertNotIn("landings", entry)

    def test_a_launch_ahead_or_with_unconfirmed_landings_has_none(self):
        for name in ("nothing-live", "hold", "scrub", "slip", "day-only", "outcomes", "years"):
            for entry in build(name)[1]["catalog.json"]["launches"]:
                self.assertNotIn("landings", entry, (name, entry["id"]))

    def test_past_launch_names_the_landing_of_each_of_its_four_flights(self):
        launches = build("past-launch")[1]["catalog.json"]["launches"]
        self.assertEqual(
            {e["id"]: e["landings"] for e in launches},
            {"launch-%d" % n: ["Booster Landing %d" % n] for n in (1, 3, 4, 5)},
        )

    def test_only_a_finished_broadcast_on_offer_of_a_launch_that_flew_gives_them(self):
        state = build("landings")[0]
        launch, video = state.launches[0], state.videos[0]
        self.assertEqual(video.launch, launch.id)
        urls = render.Urls(api="https://catalog.example/v1", media="https://video.example")
        self.assertEqual(render.landings_of(launch, [video], urls), ["Booster Catch", "Ship Catch"])
        self.assertEqual(render.landings_of(launch, [], urls), [])
        video.state = "live"
        self.assertEqual(render.landings_of(launch, [video], urls), [])
        video.state, video.ended = "ended", 1
        self.assertEqual(render.landings_of(launch, [video], urls), [])
        video.ended, video.duration = None, None
        self.assertEqual(render.landings_of(launch, [video], urls), [])
        video.duration, launch.status = 5400, "scheduled"
        self.assertEqual(render.landings_of(launch, [video], urls), [])


class SignedOffTimes(unittest.TestCase):
    def test_a_flown_launch_is_signed_off_in_the_list_and_every_time_in_its_file(self):
        files = build("landings")[1]
        for entry in files["catalog.json"]["launches"]:
            self.assertIs(entry["liftoffSignedOff"], True, entry["id"])
            launch = files["launches/%s.json" % entry["id"]]
            self.assertIs(launch["liftoffAtSignedOff"], True, entry["id"])
            self.assertTrue(launch["events"])
            for event in launch["events"]:
                self.assertIs(event["atSignedOff"], True, entry["id"])

    def test_outcomes_signs_off_nothing_and_names_no_landings(self):
        files = build("outcomes")[1]
        for entry in files["catalog.json"]["launches"]:
            self.assertNotIn("liftoffSignedOff", entry, entry["id"])
            self.assertNotIn("landings", entry, entry["id"])
        flown = [d for p, d in files.items() if p.startswith("launches/") and d["status"] == "lifted-off"]
        self.assertEqual(len(flown), 3)
        for launch in flown:
            self.assertIs(launch["liftoffAtSignedOff"], False, launch["id"])
            self.assertTrue(launch["events"])
            for event in launch["events"]:
                self.assertIs(event["atSignedOff"], False, launch["id"])

    def test_no_scenario_signs_off_a_time_before_liftoff_and_the_list_agrees_with_each_file(self):
        for name in scenarios.SCENARIOS:
            files = build(name)[1]
            for path, doc in files.items():
                if path.startswith("launches/") and doc["status"] != "lifted-off":
                    self.assertNotIn("liftoffAtSignedOff", doc, (name, path))
                    for event in doc.get("events", []):
                        self.assertNotIn("atSignedOff", event, (name, path))
            for entry in files["catalog.json"]["launches"]:
                launch = files["launches/%s.json" % entry["id"]]
                self.assertEqual(
                    entry.get("liftoffSignedOff", False), launch.get("liftoffAtSignedOff") is True, (name, entry["id"])
                )

    def test_a_launch_that_is_not_signed_off_names_no_landings(self):
        state = build("landings")[0]
        launch, video = state.launches[0], state.videos[0]
        urls = render.Urls(api="https://catalog.example/v1", media="https://video.example")
        self.assertTrue(render.landings_of(launch, [video], urls))
        launch.signed = False
        self.assertEqual(render.landings_of(launch, [video], urls), [])


class OtherScenariosHaveNoFields(unittest.TestCase):
    def test_large_stands_for_an_older_manifest_with_neither_field(self):
        manifest = build("large")[1]["catalog.json"]
        self.assertEqual(manifest["launches"], [])
        self.assertNotIn("rocket", str(manifest))
        self.assertNotIn("landingSite", str(manifest))

    def test_a_scenario_with_launches_but_not_years_sets_neither_field(self):
        for name in ("nothing-live", "past-launch", "one-live"):
            launches = build(name)[1]["catalog.json"]["launches"]
            self.assertTrue(launches, name)
            for e in launches:
                self.assertNotIn("rocket", e, name)
                self.assertNotIn("landingSite", e, name)


if __name__ == "__main__":
    unittest.main()
