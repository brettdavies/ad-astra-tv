import sys

sys.dont_write_bytecode = True

import http.client
import json
import socket
import unittest

import server
from support_server import ServerCase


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


if __name__ == "__main__":
    unittest.main()
