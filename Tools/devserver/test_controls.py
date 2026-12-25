import sys

sys.dont_write_bytecode = True

import unittest

import controls
import render
import scenarios
from support_controls import entry, files_of, fresh, launch_doc
from support_scenarios import problems
from test_scenarios import NOW

SCENARIO_FOR = {
    "golive": "nothing-live",
    "end": "one-live",
    "slip": "slip",
    "confirm": "one-live",
}


class VideoControlTests(unittest.TestCase):
    def test_golive_lists_the_video_as_live_with_a_stream_address(self):
        state = fresh("nothing-live")
        controls.apply(state, "golive", "sample-2", NOW)
        video = entry(state, "sample-2")
        self.assertEqual(video["state"], "live")
        self.assertTrue(video["streamUrl"].endswith("/sample-2/live/master.m3u8"))
        self.assertNotIn("durationSeconds", video)
        self.assertEqual(video["date"], render.iso(NOW - 60))
        self.assertEqual(problems(files_of(state)), [])

    def test_golive_on_a_finished_video_makes_it_live(self):
        state = fresh()
        controls.apply(state, "golive", "sample-3", NOW)
        self.assertEqual(entry(state, "sample-3")["state"], "live")
        self.assertEqual(problems(files_of(state)), [])

    def test_golive_refuses_a_live_video_a_posted_video_and_an_unknown_one(self):
        state = fresh()
        for value, reason in (
            ("sample-1", "already-live"),
            ("sample-99", "unknown-video"),
        ):
            with self.assertRaises(controls.ControlError) as caught:
                controls.apply(state, "golive", value, NOW)
            self.assertEqual(caught.exception.reason, reason)
        posted = next(v for v in state.videos if v.kind == "posted-video")
        with self.assertRaises(controls.ControlError) as caught:
            controls.apply(state, "golive", posted.id, NOW)
        self.assertEqual(caught.exception.reason, "not-a-broadcast")

    def test_unknown_video_error_lists_the_ones_that_exist(self):
        with self.assertRaises(controls.ControlError) as caught:
            controls.apply(fresh(), "golive", "sample-99", NOW)
        self.assertIn("sample-1", caught.exception.choices)
        self.assertEqual(caught.exception.value, "sample-99")

    def test_end_lists_the_video_as_ended_without_a_stream_address(self):
        state = fresh()
        controls.apply(state, "end", "sample-1", NOW)
        video = entry(state, "sample-1")
        self.assertEqual(video["state"], "ended")
        self.assertNotIn("streamUrl", video)
        self.assertEqual(problems(files_of(state)), [])
        self.assertIsNotNone(state.video("sample-1").ended)

    def test_end_needs_a_live_video(self):
        with self.assertRaises(controls.ControlError) as caught:
            controls.apply(fresh(), "end", "sample-2", NOW)
        self.assertEqual(caught.exception.reason, "not-live")

    def test_stream_faults_are_set_and_cleared(self):
        state = fresh()
        for action, fault in (
            ("drop", "drop"),
            ("breakstream", "break"),
            ("redirect", "redirect"),
        ):
            controls.apply(state, action, "sample-1", NOW)
            self.assertEqual(state.video("sample-1").fault, fault)
            controls.apply(state, "restore", "sample-1", NOW)
            self.assertIsNone(state.video("sample-1").fault)

    def test_stream_faults_need_a_stream_of_our_own(self):
        with self.assertRaises(controls.ControlError) as caught:
            controls.apply(fresh(), "drop", "sample-2", NOW)
        self.assertEqual(caught.exception.reason, "no-stream")
        outside = scenarios.build(
            "one-live", NOW, [("One", "https://example.test/a.m3u8")]
        )
        with self.assertRaises(controls.ControlError) as caught:
            controls.apply(outside, "drop", "sample-1", NOW)
        self.assertEqual(caught.exception.reason, "external-stream")

    def test_remove_takes_the_video_out_of_the_manifest_only(self):
        state = fresh()
        controls.apply(state, "remove", "sample-3", NOW)
        ids = [v["id"] for v in files_of(state)["catalog.json"]["videos"]]
        self.assertNotIn("sample-3", ids)
        self.assertIsNotNone(state.video("sample-3"))


class ReviewFixTests(unittest.TestCase):
    def test_no_launch_ahead_names_the_scenarios_that_have_one(self):
        with self.assertRaises(controls.ControlError) as caught:
            controls.apply(fresh("one-live"), "hold", None, NOW)
        error = caught.exception
        self.assertEqual(error.reason, "no-launch-ahead")
        self.assertIn("one-live", error.message)
        self.assertIn("nothing-live", error.message)
        self.assertIn("nothing-live", error.choices)
        self.assertNotIn("one-live", error.choices)

    def test_a_scenario_with_no_launches_says_so(self):
        with self.assertRaises(controls.ControlError) as caught:
            controls.apply(fresh("empty"), "hold", None, NOW)
        self.assertEqual(caught.exception.reason, "no-launch-ahead")
        self.assertIn("no launches", caught.exception.message)
        self.assertNotIn("lifted off", caught.exception.message)

    def test_an_empty_launch_name_means_the_next_one(self):
        state = fresh("nothing-live")
        controls.apply(state, "hold", "", NOW)
        self.assertEqual(state.launch("launch-2").status, "holding")

    def test_names_that_do_not_exist_are_bad_requests(self):
        cases = (
            ("golive", "sample-99"),
            ("hold", "launch-99"),
            ("confirm", "No Such Event"),
            ("scenario", "nope"),
        )
        for action, value in cases:
            with self.assertRaises(controls.ControlError) as caught:
                controls.apply(fresh(), action, value, NOW)
            self.assertEqual(caught.exception.status, 400, action)

    def test_a_long_video_list_says_how_many_more(self):
        with self.assertRaises(controls.ControlError) as caught:
            controls.apply(fresh("large"), "golive", "sample-99999", NOW)
        self.assertRegex(caught.exception.message, r"and \d+ more")
        self.assertIn("sample-2", caught.exception.choices)

    def test_only_true_and_on_turn_a_switch_on(self):
        for bad in (1, "true", "yes", 0):
            with self.assertRaises(controls.ControlError) as caught:
                controls.apply(fresh(), "down", bad, NOW)
            self.assertEqual(caught.exception.reason, "bad-value", bad)
        state = fresh()
        controls.apply(state, "down", "on", NOW)
        self.assertTrue(state.down)

    def test_an_error_from_apply_all_carries_the_failing_action(self):
        with self.assertRaises(controls.ControlError) as caught:
            controls.apply_all(fresh(), {"end": "sample-1", "golive": "sample-99"}, NOW)
        self.assertEqual(caught.exception.action, "golive")


class CodeReviewFixTests(unittest.TestCase):
    def test_a_scenario_name_that_is_not_text_is_an_unknown_scenario(self):
        for bad in ([1], {}, 3, None, True):
            with self.assertRaises(controls.ControlError) as caught:
                controls.apply(fresh(), "scenario", bad, NOW)
            self.assertEqual(
                (caught.exception.reason, caught.exception.status),
                ("unknown-scenario", 400),
                bad,
            )

    def test_advance_and_slip_stop_at_a_day(self):
        for action in ("advance", "slip"):
            state = fresh("slip")
            controls.apply(state, action, 86_400, NOW)
            with self.assertRaises(controls.ControlError) as caught:
                controls.apply(fresh("slip"), action, 86_401, NOW)
            self.assertEqual(
                (caught.exception.reason, caught.exception.status),
                ("bad-value", 400),
                action,
            )
            self.assertIn("86400", caught.exception.message)

    def test_a_dropped_stream_can_be_restored_after_its_video_is_removed(self):
        state = fresh("one-live")
        state = controls.apply_all(
            state, {"drop": "sample-1", "remove": "sample-1"}, NOW
        )
        self.assertEqual(state.video("sample-1").fault, "drop")
        controls.apply(state, "restore", "sample-1", NOW)
        self.assertIsNone(state.video("sample-1").fault)

    def test_a_video_says_which_folder_holds_its_stream(self):
        state = fresh("one-live")
        self.assertEqual(state.video("sample-1").stream_folder(), "live")
        self.assertIsNone(state.video("sample-2").stream_folder())
        controls.apply(state, "end", "sample-1", NOW)
        self.assertEqual(state.video("sample-1").stream_folder(), "live")
        recorded = fresh("extras").video("sample-3")
        self.assertEqual(recorded.stream_folder(), "replay")
        self.assertEqual(recorded.has_stream(), True)


class ServerControlTests(unittest.TestCase):
    def test_freeze_keeps_generated_at_and_hides_later_changes(self):
        state = fresh("slip")
        controls.apply(state, "freeze", None, NOW)
        controls.apply(state, "slip", 600, NOW + 30)
        doc = launch_doc(state, "launch-2", NOW + 30)
        self.assertEqual(doc["generatedAt"], render.iso(NOW))
        self.assertEqual(doc["clockCheckedAt"], render.iso(NOW))
        self.assertEqual(doc["plannedLiftoffAt"], render.iso(NOW + 12 * 60))
        self.assertEqual(
            files_of(state, NOW + 30)["catalog.json"]["generatedAt"], render.iso(NOW)
        )

    def test_freeze_can_be_turned_off(self):
        state = fresh("slip")
        controls.apply(state, "freeze", True, NOW)
        controls.apply(state, "freeze", "off", NOW + 30)
        self.assertEqual(
            launch_doc(state, "launch-2", NOW + 30)["generatedAt"], render.iso(NOW + 30)
        )

    def test_advance_moves_the_times_earlier_and_not_the_clock(self):
        state = fresh("nothing-live")
        before = launch_doc(state, "launch-2")
        controls.apply(state, "advance", 60, NOW)
        after = launch_doc(state, "launch-2", NOW + 10)
        self.assertEqual(
            render.parse(before["plannedLiftoffAt"])
            - render.parse(after["plannedLiftoffAt"]),
            60,
        )
        self.assertEqual(after["clockCheckedAt"], render.iso(NOW + 10))
        self.assertEqual(after["generatedAt"], render.iso(NOW + 10))
        self.assertEqual(problems(files_of(state)), [])

    def test_advance_moves_start_and_liftoff_times_too(self):
        state = fresh()
        controls.apply(state, "advance", 120, NOW)
        self.assertEqual(entry(state, "sample-1")["date"], render.iso(NOW - 1800 - 120))
        self.assertEqual(
            launch_doc(state, "launch-1")["liftoffAt"], render.iso(NOW - 600 - 120)
        )

    def test_advance_needs_whole_seconds_from_zero(self):
        for bad in ("x", -1, 2.5, None):
            with self.assertRaises(controls.ControlError):
                controls.apply(fresh(), "advance", bad, NOW)

    def test_down_and_hang_toggle(self):
        state = fresh()
        for action in ("down", "hang"):
            controls.apply(state, action, None, NOW)
            self.assertTrue(getattr(state, action))
            controls.apply(state, action, False, NOW)
            self.assertFalse(getattr(state, action))

    def test_scenario_resets_everything_and_re_anchors_the_time(self):
        state = fresh()
        controls.apply(state, "advance", 500, NOW)
        controls.apply(state, "down", None, NOW)
        controls.apply(state, "freeze", None, NOW)
        state = controls.apply(state, "scenario", "nothing-live", NOW + 1000)
        self.assertEqual(
            (state.scenario, state.base, state.down, state.frozen),
            ("nothing-live", NOW + 1000, False, None),
        )

    def test_unknown_scenario_and_action_list_what_exists(self):
        for action, value, reason in (
            ("scenario", "nope", "unknown-scenario"),
            ("nope", 1, "unknown-action"),
        ):
            with self.assertRaises(controls.ControlError) as caught:
                controls.apply(fresh(), action, value, NOW)
            self.assertEqual(caught.exception.reason, reason)
            self.assertTrue(caught.exception.choices)

    def test_several_actions_apply_in_order_and_all_or_nothing(self):
        state = fresh()
        done = controls.apply_all(
            state, {"scenario": "nothing-live", "golive": "sample-2"}, NOW
        )
        self.assertEqual(done.video("sample-2").state, "live")
        with self.assertRaises(controls.ControlError):
            controls.apply_all(state, {"end": "sample-1", "golive": "sample-99"}, NOW)
        self.assertEqual(state.video("sample-1").state, "live")


class ShapeAfterControlsTests(unittest.TestCase):
    def test_documents_stay_valid_after_each_control(self):
        steps = (
            (
                "nothing-live",
                ("golive", "sample-2"),
                ("end", "sample-2"),
                ("remove", "sample-2"),
            ),
            (
                "one-live",
                ("end", "sample-1"),
                ("confirm", "Ship Catch"),
                ("unlist", "Payload Deploy"),
                ("advance", 3600),
            ),
            (
                "hold",
                ("slip", 60),
                ("scrub", None),
                ("slip", 600),
                ("liftoff", None),
                ("advance", 7200),
            ),
            (
                "day-only",
                ("hold", None),
                ("liftoff", None),
                ("advance", 86_400),
                ("advance", 3_600),
            ),
            ("two-live", ("golive", "sample-2"), ("advance", 300), ("freeze", None)),
        )
        for name, *actions in steps:
            state = fresh(name)
            for action, value in actions:
                controls.apply(state, action, value, NOW)
                self.assertEqual(problems(files_of(state)), [], (name, action))


if __name__ == "__main__":
    unittest.main()
