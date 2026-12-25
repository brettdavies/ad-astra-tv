"""The scenarios: each builds a State from a base time.

Videos are numbered sample-1, sample-3, sample-4, and so on. sample-2 is always
an upcoming broadcast, so `golive` has something to start in every scenario.
"""

import sys

sys.dont_write_bytecode = True

from typing import Callable, Dict, List, Optional, Tuple

from model import Event, Launch, State, Video

MINUTE, HOUR, DAY = 60, 3600, 86_400
SPARE = 2


def plan_events(suffix: str = "") -> List[Event]:
    return [
        Event("other", "Max Q" + suffix, 68),
        Event("stage-separation", "Stage Separation" + suffix, 149),
        Event("land-catch", "Booster Landing" + suffix, 503, before=30),
        Event("deploy", "Payload Deploy" + suffix, 3721),
    ]


class Builder:
    def __init__(self, name: str, now: int):
        self.state = State(scenario=name, base=int(now))
        self.number = 1

    def video(
        self, n: int, kind: str, state: Optional[str], date: int, **fields
    ) -> Video:
        word = "Film" if kind == "posted-video" else "Flight"
        video = Video(
            id="sample-%d" % n,
            title="Sample %s %d" % (word, n),
            kind=kind,
            state=state,
            date=date,
            **fields,
        )
        self.state.videos.append(video)
        return video

    def next_number(self) -> int:
        n = self.number
        self.number += 2 if n == 1 else 1
        return n

    def finished(self, age: int, kind: str = "broadcast") -> Video:
        n = self.next_number()
        duration = 6 * (300 + (n * 97) % 1200)
        state = "ended" if kind == "broadcast" else None
        return self.video(
            n, kind, state, -(age * DAY + HOUR * (n % 7)), duration=duration
        )

    def live(self, started_ago: int) -> Video:
        return self.video(self.next_number(), "broadcast", "live", -started_ago)

    def spare(self, date: int) -> Video:
        return self.video(SPARE, "broadcast", "upcoming", date)

    def attach(self, video: Video, **fields) -> Launch:
        n = video.id.split("-")[1]
        launch = Launch(id="launch-" + n, title="Sample Launch " + n, **fields)
        video.launch = launch.id
        self.state.launches.append(launch)
        return launch

    def flown(self, video: Video, liftoff: int, events: List[Event]) -> Launch:
        return self.attach(video, status="lifted-off", liftoff=liftoff, events=events)


def past_events(n: int) -> List[Event]:
    return [
        Event("other", "Max Q %d" % n, 58),
        Event("land-catch", "Booster Landing %d" % n, 389, confirmed=True, before=30),
    ]


def library(b: Builder, count: int, flown: int = 3) -> None:
    for age in range(1, count + 1):
        posted = age % 5 == 0
        video = b.finished(age, "posted-video" if posted else "broadcast")
        if not posted and age <= flown:
            n = int(video.id.split("-")[1])
            b.flown(video, video.date + 20 * MINUTE, plan_events(" %d" % n))


def with_spare(b: Builder) -> None:
    b.spare(3 * HOUR)


def nothing_live(b: Builder) -> None:
    countdown(b, "scheduled", 10 * MINUTE)
    library(b, 25)


def countdown(
    b: Builder, status: str, planned: Optional[int], precision: str = "minute"
) -> None:
    video = b.spare(planned - 5 * MINUTE if planned is not None else HOUR)
    scrubbed = -MINUTE if status == "scrubbed" else None
    b.attach(
        video,
        status=status,
        planned=planned,
        precision=precision,
        scrubbed=scrubbed,
        events=plan_events(),
    )


def flight_in_progress(b: Builder, started_ago: int, liftoff: int) -> Video:
    video = b.live(started_ago)
    events = [
        Event("stage-separation", "Stage Separation", 3 * MINUTE),
        Event("land-catch", "Booster Landing", 6 * MINUTE, confirmed=True),
        Event("land-catch", "Ship Catch", 8 * MINUTE),
        Event("deploy", "Payload Deploy", 12 * MINUTE),
    ]
    b.flown(video, liftoff, events)
    return video


def one_live(b: Builder) -> None:
    flight_in_progress(b, 30 * MINUTE, -10 * MINUTE)
    library(b, 12)
    with_spare(b)


def two_live(b: Builder) -> None:
    flight_in_progress(b, 25 * MINUTE, -5 * MINUTE)
    ahead = b.live(15 * MINUTE)
    b.attach(ahead, status="scheduled", planned=10 * MINUTE, events=plan_events(" 3"))
    library(b, 8)
    with_spare(b)


def five_live(b: Builder) -> None:
    flight_in_progress(b, 10 * MINUTE, -2 * MINUTE)
    for minutes in (15, 20, 25, 30):
        b.live(minutes * MINUTE)
    library(b, 8)
    with_spare(b)


def past_launch(b: Builder) -> None:
    for age, liftoff, length, extra in (
        (
            3,
            2816,
            DAY,
            [Event("other", "Deorbit Burn", 77_727), Event("other", "Reentry", 79_801)],
        ),
        (6, 2972, 3 * HOUR, []),
        (9, 1200, 2 * HOUR, []),
        (12, 600, HOUR, []),
    ):
        video = b.finished(age)
        video.duration = length
        b.flown(
            video,
            video.date + liftoff,
            past_events(int(video.id.split("-")[1])) + extra,
        )
    with_spare(b)


def extras(b: Builder) -> None:
    film = b.finished(1, "posted-video")
    film.duration, film.captions = 120, True
    film.moments = [
        {"title": "Opening", "at": 0},
        {"title": "The Return", "at": 65, "clipAfter": 20},
    ]
    captioned = b.finished(2)
    captioned.captions = True
    talk = b.finished(3, "posted-video")
    talk.moments = [
        {"title": "Introduction", "at": 30},
        {"title": "Questions", "at": 300, "clipBefore": 0},
    ]
    b.finished(4, "posted-video")
    with_spare(b)


def short_title(b: Builder) -> None:
    flight_in_progress(b, 20 * MINUTE, -5 * MINUTE)
    for age in range(1, 8):
        b.finished(age)
    for index, video in enumerate(b.state.videos):
        video.short = video.title if index % 3 else None
        video.title += " Orbital Demonstration Mission"
    with_spare(b)


def long_title(n: int) -> str:
    text = (
        "Sample Flight %d: a deliberately long title that fills all eighty characters"
        % n
    )[:80]
    return text.rstrip() + "x" * (80 - len(text.rstrip()))


def long_titles(b: Builder) -> None:
    b.live(20 * MINUTE)
    for age in range(1, 12):
        b.finished(age)
    for video in b.state.videos:
        video.title = long_title(int(video.id.split("-")[1]))
    with_spare(b)


def large(b: Builder) -> None:
    library(b, 300, flown=0)
    with_spare(b)


def vehicle(index: int) -> Tuple[str, Optional[str]]:
    """Rocket and landing site of the index-th launch, newest first: 15 Starship, 4 Falcon Heavy, 461 Falcon 9."""
    if index % 32 == 16:
        return "starship", "tower" if (index // 32) % 3 == 0 else None
    if index % 120 == 60:
        return "falcon-heavy", "land"
    if index % 29 == 5:
        return "falcon-9", None
    return "falcon-9", "land" if index % 7 == 3 else "drone-ship"


def years(b: Builder) -> None:
    for count, age in enumerate(range(1, 1200, 2), start=1):
        posted = count % 5 == 0
        video = b.finished(age, "posted-video" if posted else "broadcast")
        if not posted:
            n = int(video.id.split("-")[1])
            b.flown(video, video.date + 20 * MINUTE, plan_events(" %d" % n))
    for index, launch in enumerate(b.state.launches):
        launch.rocket, launch.landing_site = vehicle(index)
    with_spare(b)


def outcomes(b: Builder) -> None:
    flights = (
        (
            "tower",
            7200,
            [
                Event("other", "Max Q", 68),
                Event("stage-separation", "Hot-staging", 141),
                Event("land-catch", "Booster Catch", 400, before=30, outcome="aborted"),
                Event("other", "Ship Engine Cutoff", 489),
                Event("land-catch", "Ship Catch", 3600, before=30, outcome="lost"),
            ],
        ),
        (
            "drone-ship",
            None,
            [
                Event("other", "Max Q", 68),
                Event("stage-separation", "Stage Separation", 149),
                Event("land-catch", "Booster Landing", 503, before=30, outcome="lost"),
            ],
        ),
        (
            "land",
            None,
            [
                Event("other", "Max Q", 68),
                Event("stage-separation", "Stage Separation", 149),
                Event("land-catch", "Booster Landing", 480, confirmed=True, before=30),
            ],
        ),
    )
    for age, (site, length, events) in enumerate(flights, start=1):
        video = b.finished(age)
        video.duration = length or video.duration
        launch = b.flown(video, video.date + 10 * MINUTE, events)
        launch.landing_site = site
        launch.signed = False
    with_spare(b)


def landing(title: str, at: int, **fields) -> Event:
    return Event("land-catch", title, at, before=30, **fields)


def landings(b: Builder) -> None:
    def events(stage: str, *landed: Event) -> List[Event]:
        return [
            Event("other", "Max Q", 68),
            Event("stage-separation", stage, 141),
            *landed,
        ]

    yes = {"confirmed": True}
    flights = (
        (
            "starship",
            "tower",
            20 * MINUTE,
            5400,
            events(
                "Hot-staging",
                landing("Booster Catch", 410, **yes),
                landing("Ship Catch", 3300, **yes),
            ),
        ),
        (
            "starship",
            "tower",
            4 * MINUTE,
            5400,
            events(
                "Hot-staging",
                landing("Booster Catch", 432, **yes),
                landing("Ship Catch", 3420, **yes),
            ),
        ),
        (
            "starship",
            "tower",
            10 * MINUTE,
            5400,
            events(
                "Hot-staging",
                landing("Booster Catch", 400, outcome="aborted"),
                landing("Ship Splashdown", 3000, **yes),
            ),
        ),
        (
            "falcon-9",
            "drone-ship",
            15 * MINUTE,
            3000,
            events("Stage Separation", landing("Booster Landing", 503, **yes)),
        ),
        (
            "falcon-9",
            "land",
            12 * MINUTE,
            2400,
            events("Stage Separation", landing("Booster Landing", 478, **yes)),
        ),
        (
            "starship",
            "tower",
            25 * MINUTE,
            5400,
            events(
                "Hot-staging",
                landing("Booster Catch", 420, **yes),
                landing("Ship Catch", 3180, **yes),
            ),
        ),
    )
    year_back = 400
    for age, (rocket, site, lead, length, flight) in enumerate(flights, start=1):
        video = b.finished(year_back if age == len(flights) else age)
        video.duration = length
        launch = b.flown(video, video.date + lead, flight)
        launch.rocket, launch.landing_site = rocket, site
    with_spare(b)


def two_lists(b: Builder) -> None:
    years(b)
    b.state.split = True


def empty(b: Builder) -> None:
    pass


def hold(b: Builder) -> None:
    countdown(b, "holding", 4 * MINUTE)
    library(b, 6)


def scrub(b: Builder) -> None:
    countdown(b, "scrubbed", None)
    library(b, 6)


def slip(b: Builder) -> None:
    countdown(b, "scheduled", 12 * MINUTE)
    library(b, 6)


def day_only(b: Builder) -> None:
    countdown(b, "scheduled", DAY + 8 * HOUR, "day")
    library(b, 6)


Entry = Tuple[Callable[[Builder], None], str]
SCENARIOS: Dict[str, Entry] = {
    "nothing-live": (
        nothing_live,
        "25 finished videos and an upcoming broadcast with a launch in 10 minutes",
    ),
    "one-live": (
        one_live,
        "one broadcast live for 30 minutes, 10 minutes past liftoff, and 12 finished",
    ),
    "two-live": (two_live, "two live broadcasts, one before liftoff and one after"),
    "five-live": (five_live, "five live broadcasts"),
    "hold": (hold, "a countdown on hold, 4 minutes out"),
    "scrub": (scrub, "a launch that was called off"),
    "day-only": (day_only, "a launch with only a date"),
    "slip": (slip, "a launch 12 minutes ahead"),
    "past-launch": (
        past_launch,
        "four finished launches at different liftoff offsets, the first 24 hours long",
    ),
    "extras": (extras, "videos with moments and captions"),
    "short-title": (short_title, "videos with and without short titles"),
    "long-titles": (long_titles, "12 videos with 80-character titles, one live"),
    "large": (large, "300 finished videos"),
    "years": (years, "600 finished videos over 40 months, 480 of them with a launch"),
    "two-lists": (
        two_lists,
        "the 600 videos of years, the older ones in a history file",
    ),
    "empty": (empty, "no videos and no launches"),
    "landings": (
        landings,
        "six past flights: three Starships with a booster and ship catch (the last one a year back), one with a catch called off and a ship splashdown, two Falcon 9",
    ),
    "outcomes": (
        outcomes,
        "three past flights: a catch called off and a ship lost, a booster lost, a landing that worked",
    ),
}


def build(
    name: str, now: int, streams: Optional[List[Tuple[str, str]]] = None
) -> State:
    builder = Builder(name, now)
    SCENARIOS[name][0](builder)
    state = builder.state
    if streams:
        state.streams = list(streams)
        for index, video in enumerate(state.videos):
            title, address = streams[index % len(streams)]
            video.title, video.short, video.external = (
                title[:80].strip() or video.title,
                None,
                address,
            )
    return state
