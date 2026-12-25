import sys

sys.dont_write_bytecode = True

import unittest

import controls
import render
from support_controls import files_of, fresh, launch_doc
from support_scenarios import problems
from test_scenarios import NOW


class LaunchControlTests(unittest.TestCase):
    def test_hold_keeps_the_planned_time_and_adds_the_clock_check(self):
        state = fresh("nothing-live")
        controls.apply(state, "hold", None, NOW)
        doc = launch_doc(state, "launch-2")
        self.assertEqual(doc["status"], "holding")
        self.assertEqual(doc["plannedLiftoffAt"], render.iso(NOW + 600))
        self.assertEqual(problems(files_of(state)), [])

    def test_scrub_removes_the_planned_time_from_both_files(self):
        state = fresh("nothing-live")
        controls.apply(state, "scrub", True, NOW)
        files = files_of(state)
        self.assertEqual(files["launches/launch-2.json"]["status"], "scrubbed")
        self.assertNotIn("plannedLiftoffAt", files["launches/launch-2.json"])
        entry_ = next(
            x for x in files["catalog.json"]["launches"] if x["id"] == "launch-2"
        )
        self.assertNotIn("plannedLiftoffAt", entry_)
        self.assertEqual(problems(files), [])

    def test_liftoff_sets_the_time_and_clears_the_planned_one(self):
        state = fresh("nothing-live")
        controls.apply(state, "liftoff", "launch-2", NOW + 5)
        files = files_of(state, NOW + 5)
        self.assertEqual(
            files["launches/launch-2.json"]["liftoffAt"], render.iso(NOW + 5)
        )
        entry_ = next(
            x for x in files["catalog.json"]["launches"] if x["id"] == "launch-2"
        )
        self.assertNotIn("plannedLiftoffAt", entry_)
        self.assertEqual(problems(files), [])

    def test_slip_moves_the_planned_time_later_in_both_files(self):
        state = fresh("slip")
        controls.apply(state, "slip", 120, NOW)
        files = files_of(state)
        want = render.iso(NOW + 12 * 60 + 120)
        self.assertEqual(files["launches/launch-2.json"]["plannedLiftoffAt"], want)
        self.assertEqual(
            next(x for x in files["catalog.json"]["launches"] if x["id"] == "launch-2")[
                "plannedLiftoffAt"
            ],
            want,
        )
        self.assertEqual(problems(files), [])

    def test_slip_runs_a_held_launch_again(self):
        state = fresh("hold")
        controls.apply(state, "slip", 300, NOW)
        doc = launch_doc(state, "launch-2")
        self.assertEqual(
            (doc["status"], doc["plannedLiftoffAt"]),
            ("scheduled", render.iso(NOW + 4 * 60 + 300)),
        )

    def test_slip_gives_a_called_off_launch_a_new_time(self):
        state = fresh("scrub")
        controls.apply(state, "slip", 3600, NOW)
        doc = launch_doc(state, "launch-2")
        self.assertEqual(
            (doc["status"], doc["plannedLiftoffAt"]),
            ("scheduled", render.iso(NOW + 3600)),
        )
        self.assertEqual(problems(files_of(state)), [])

    def test_slip_needs_a_whole_number_of_seconds_above_zero(self):
        for bad in ("soon", 0, -5, 1.5, True, None):
            with self.assertRaises(controls.ControlError) as caught:
                controls.apply(fresh("slip"), "slip", bad, NOW)
            self.assertEqual(caught.exception.reason, "bad-value", bad)

    def test_wrong_state_is_refused(self):
        cases = (
            ("one-live", "hold", "no-launch-ahead"),
            ("hold", "hold", "not-scheduled"),
            ("scrub", "liftoff", "not-counting-down"),
        )
        for name, action, reason in cases:
            with self.assertRaises(controls.ControlError) as caught:
                controls.apply(fresh(name), action, None, NOW)
            self.assertEqual(caught.exception.reason, reason, (name, action))

    def test_confirm_marks_the_landing_confirmed(self):
        state = fresh()
        controls.apply(state, "confirm", "Ship Catch", NOW)
        events = launch_doc(state, "launch-1")["events"]
        self.assertTrue(
            next(e for e in events if e["title"] == "Ship Catch")["confirmed"]
        )
        self.assertEqual(problems(files_of(state)), [])

    def test_confirm_needs_a_landing_after_liftoff(self):
        for name, title, reason in (
            ("one-live", "Payload Deploy", "not-a-landing"),
            ("nothing-live", "Booster Landing", "not-lifted-off"),
            ("one-live", "Nope", "unknown-event"),
        ):
            with self.assertRaises(controls.ControlError) as caught:
                controls.apply(fresh(name), "confirm", title, NOW)
            self.assertEqual(caught.exception.reason, reason, title)

    def test_an_event_title_shared_by_two_launches_must_name_its_launch(self):
        state = fresh("two-live")
        state.launch("launch-1").events[0].title = "Stage Separation 3"
        with self.assertRaises(controls.ControlError) as caught:
            controls.apply(state, "unlist", "Stage Separation 3", NOW)
        self.assertEqual(caught.exception.reason, "ambiguous-event")
        controls.apply(state, "unlist", "launch-3/Stage Separation 3", NOW)
        self.assertNotIn(
            "Stage Separation 3",
            [e["title"] for e in launch_doc(state, "launch-3")["events"]],
        )
        self.assertIn(
            "Stage Separation 3",
            [e["title"] for e in launch_doc(state, "launch-1")["events"]],
        )

    def test_unlist_removes_the_event(self):
        state = fresh()
        controls.apply(state, "unlist", "booster landing", NOW)
        self.assertNotIn(
            "Booster Landing",
            [e["title"] for e in launch_doc(state, "launch-1")["events"]],
        )

    def test_launchfile_off_and_on(self):
        state = fresh()
        controls.apply(state, "launchfile", "off", NOW)
        self.assertFalse(state.launchfile)
        controls.apply(state, "launchfile", "on", NOW)
        self.assertTrue(state.launchfile)
        with self.assertRaises(controls.ControlError):
            controls.apply(state, "launchfile", None, NOW)


if __name__ == "__main__":
    unittest.main()
