"""The /control actions. Each one changes a State; a refused one raises ControlError."""

import sys

sys.dont_write_bytecode = True

import copy
from typing import Callable, Dict, List, Optional, Tuple

import scenarios
from model import COUNTING_DOWN, Event, Launch, State, Video

MAX_SECONDS = 86_400


class ControlError(Exception):
    def __init__(
        self,
        reason: str,
        message: str,
        value=None,
        status: int = 409,
        choices: Optional[List[str]] = None,
    ):
        super().__init__(message)
        self.reason, self.message, self.value, self.status = (
            reason,
            message,
            value,
            status,
        )
        self.choices = choices or []
        self.action: Optional[str] = None


def some(items: List[str], limit: int = 12) -> str:
    shown = ", ".join(items[:limit]) or "none"
    return shown + (" and %d more" % (len(items) - limit) if len(items) > limit else "")


def switch(value, name: str) -> bool:
    if value is None or value is True or value == "" or value == "on":
        return True
    if value is False or value == "off":
        return False
    raise ControlError("bad-value", "%s takes on or off." % name, value, 400)


def find_video(state: State, value, unlisted: bool = False) -> Video:
    video = state.video(value) if isinstance(value, str) else None
    if video is None or not (video.listed or unlisted):
        ids = [v.id for v in state.videos if v.listed]
        raise ControlError(
            "unknown-video",
            "No video %s here. Videos: %s." % (value, some(ids)),
            value,
            400,
            ids,
        )
    return video


def stream_video(state: State, value) -> Video:
    video = find_video(state, value, unlisted=True)
    if video.external:
        raise ControlError(
            "external-stream",
            "%s plays an address from --streams, which this server cannot change."
            % video.id,
            value,
        )
    if not video.has_stream():
        raise ControlError("no-stream", "%s has no stream yet." % video.id, value)
    return video


def scenarios_with_launch_ahead() -> List[str]:
    return [
        name
        for name in sorted(scenarios.SCENARIOS)
        if any(x.status != "lifted-off" for x in scenarios.build(name, 0).launches)
    ]


def find_launch(state: State, value) -> Launch:
    if isinstance(value, str) and value:
        launch = state.launch(value)
        if launch is None:
            ids = [x.id for x in state.launches]
            raise ControlError(
                "unknown-launch",
                "No launch %s here. Launches: %s." % (value, some(ids)),
                value,
                400,
                ids,
            )
        return launch
    ahead = [x for x in state.launches if x.status != "lifted-off"]
    if not ahead:
        why = (
            "has no launch ahead (every one has lifted off)"
            if state.launches
            else "has no launches"
        )
        with_one = scenarios_with_launch_ahead()
        raise ControlError(
            "no-launch-ahead",
            "%s %s. Scenarios with one: %s." % (state.scenario, why, some(with_one)),
            choices=with_one,
        )
    return ahead[0]


def find_event(state: State, value) -> Tuple[Launch, Event]:
    name = str(value).lower()
    found = [
        (x, e)
        for x in state.launches
        for e in x.events
        if name in (e.title.lower(), "%s/%s" % (x.id, e.title.lower()))
    ]
    handles = ["%s/%s" % (x.id, e.title) for x in state.launches for e in x.events]
    if not found:
        raise ControlError(
            "unknown-event",
            "No event %s here. Events: %s." % (value, some(handles)),
            value,
            400,
            handles,
        )
    if len(found) > 1:
        both = ["%s/%s" % (x.id, e.title) for x, e in found]
        raise ControlError(
            "ambiguous-event",
            "%s is in more than one launch. Use one of: %s." % (value, ", ".join(both)),
            value,
            409,
            both,
        )
    return found[0]


def whole_seconds(value, name: str, minimum: int) -> int:
    if (
        isinstance(value, bool)
        or not isinstance(value, int)
        or not minimum <= value <= MAX_SECONDS
    ):
        raise ControlError(
            "bad-value",
            "%s takes a whole number of seconds, from %d to %d."
            % (name, minimum, MAX_SECONDS),
            value,
            400,
        )
    return value


def scenario(state: State, value, now: int) -> State:
    if not isinstance(value, str) or value not in scenarios.SCENARIOS:
        names = sorted(scenarios.SCENARIOS)
        raise ControlError(
            "unknown-scenario",
            "No scenario %s. Scenarios: %s." % (value, ", ".join(names)),
            value,
            400,
            names,
        )
    return scenarios.build(value, now, state.streams)


def golive(state: State, value, now: int) -> None:
    video = find_video(state, value)
    if video.kind != "broadcast":
        raise ControlError(
            "not-a-broadcast",
            "%s is a posted video, which is never live." % video.id,
            value,
        )
    if video.state == "live":
        raise ControlError("already-live", "%s is already live." % video.id, value)
    video.state, video.duration, video.ended, video.fault = "live", None, None, None
    video.date = now - 60 - state.base


def end(state: State, value, now: int) -> None:
    video = find_video(state, value)
    if video.state != "live":
        raise ControlError("not-live", "%s is not live." % video.id, value)
    video.state, video.ended = "ended", now - state.base


def fault(name: Optional[str]) -> Callable[[State, object, int], None]:
    def apply_fault(state: State, value, now: int) -> None:
        stream_video(state, value).fault = name

    return apply_fault


def remove(state: State, value, now: int) -> None:
    find_video(state, value).listed = False


def hold(state: State, value, now: int) -> None:
    launch = find_launch(state, value)
    if launch.status != "scheduled":
        raise ControlError(
            "not-scheduled",
            "%s is %s, and only a scheduled launch can be held."
            % (launch.id, launch.status),
            value,
        )
    launch.status = "holding"


def scrub(state: State, value, now: int) -> None:
    launch = find_launch(state, value)
    if launch.status not in COUNTING_DOWN:
        raise ControlError(
            "not-counting-down",
            "%s is %s, not counting down." % (launch.id, launch.status),
            value,
        )
    launch.status, launch.planned, launch.scrubbed = "scrubbed", None, now - state.base


def liftoff(state: State, value, now: int) -> None:
    launch = find_launch(state, value)
    if launch.status not in COUNTING_DOWN:
        raise ControlError(
            "not-counting-down",
            "%s is %s, not counting down." % (launch.id, launch.status),
            value,
        )
    launch.status, launch.planned, launch.scrubbed, launch.liftoff = (
        "lifted-off",
        None,
        None,
        now - state.base,
    )


def slip(state: State, value, now: int) -> None:
    seconds = whole_seconds(value, "slip", 1)
    launch = find_launch(state, None)
    launch.planned = (
        now - state.base if launch.planned is None else launch.planned
    ) + seconds
    launch.status, launch.scrubbed = "scheduled", None


def confirm(state: State, value, now: int) -> None:
    launch, event = find_event(state, value)
    if event.kind != "land-catch":
        raise ControlError(
            "not-a-landing", "%s is not a landing or catch." % event.title, value
        )
    if launch.status != "lifted-off":
        raise ControlError(
            "not-lifted-off",
            "%s has not lifted off, so nothing can be confirmed." % launch.id,
            value,
        )
    event.confirmed = True


def unlist(state: State, value, now: int) -> None:
    launch, event = find_event(state, value)
    launch.events.remove(event)


def launchfile(state: State, value, now: int) -> None:
    if value not in ("on", "off", True, False):
        raise ControlError("bad-value", "launchfile takes on or off.", value, 400)
    state.launchfile = switch(value, "launchfile")


def toggle(attribute: str) -> Callable[[State, object, int], None]:
    def apply_toggle(state: State, value, now: int) -> None:
        setattr(state, attribute, switch(value, attribute))

    return apply_toggle


def freeze(state: State, value, now: int) -> None:
    if not switch(value, "freeze"):
        state.frozen = None
    elif state.frozen is None:
        state.frozen = (copy.deepcopy(state), now)


def advance(state: State, value, now: int) -> None:
    state.base -= whole_seconds(value, "advance", 0)


ACTIONS: Dict[str, Callable] = {
    "scenario": scenario,
    "golive": golive,
    "end": end,
    "drop": fault("drop"),
    "restore": fault(None),
    "remove": remove,
    "breakstream": fault("break"),
    "redirect": fault("redirect"),
    "hold": hold,
    "scrub": scrub,
    "liftoff": liftoff,
    "slip": slip,
    "confirm": confirm,
    "unlist": unlist,
    "launchfile": launchfile,
    "freeze": freeze,
    "down": toggle("down"),
    "hang": toggle("hang"),
    "advance": advance,
}


USAGE: Dict[str, str] = {
    "scenario": "NAME: start over with another scenario; resets everything",
    "golive": "ID: make a broadcast live, with a minute of video already behind it",
    "end": "ID: end a live broadcast; the manifest drops its address and it ends",
    "drop": "ID: fail every request for its stream with 503",
    "restore": "ID: undo drop, breakstream, or redirect",
    "remove": "ID: take the video out of the manifest; its stream keeps playing",
    "breakstream": "ID: answer 404 for its stream",
    "redirect": "ID: send its master playlist to the same path on localhost",
    "hold": "LAUNCH|null: hold a launch (null: the next one)",
    "scrub": "LAUNCH|null: call a launch off (null: the next one)",
    "liftoff": "LAUNCH|null: lift a launch off now (null: the next one)",
    "slip": "SECONDS: move the next launch later; after a hold or scrub, reschedule it",
    "confirm": "EVENT: confirm a landing, by title or LAUNCH/TITLE",
    "unlist": "EVENT: delete an event, by title or LAUNCH/TITLE",
    "launchfile": "on|off: serve launch files, or answer 404 for them",
    "freeze": "[on|off]: stop the data files from updating",
    "down": "[on|off]: answer 503 for the data files",
    "hang": "[on|off]: never answer for the data files",
    "advance": "SECONDS: move planned, start, and liftoff times that much earlier",
}


def apply(state: State, name: str, value, now: int) -> State:
    action = ACTIONS.get(name)
    if action is None:
        raise ControlError(
            "unknown-action",
            "No action %s. Actions: %s." % (name, ", ".join(ACTIONS)),
            name,
            400,
            list(ACTIONS),
        )
    return action(state, value, now) or state


def apply_all(state: State, requests: Dict[str, object], now: int) -> State:
    working = copy.deepcopy(state)
    for name, value in requests.items():
        try:
            working = apply(working, name, value, now)
        except ControlError as error:
            error.action = name
            raise
    return working
