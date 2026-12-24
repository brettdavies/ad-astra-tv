"""What the server knows: videos, launches, and the times they hang on.

Every time is an offset in whole seconds from `State.base`, so moving `base`
moves every planned, start, and liftoff time at once.
"""

import sys

sys.dont_write_bytecode = True

from dataclasses import dataclass, field
from datetime import datetime, timezone
from typing import Dict, List, Optional, Tuple


COUNTING_DOWN = ("scheduled", "holding")


def iso(epoch: int) -> str:
    return datetime.fromtimestamp(epoch, tz=timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


@dataclass
class Event:
    kind: str
    title: str
    at: int
    confirmed: bool = False
    before: Optional[int] = None
    after: Optional[int] = None
    outcome: Optional[str] = None


@dataclass
class Launch:
    id: str
    title: str
    short: Optional[str] = None
    status: str = "scheduled"
    planned: Optional[int] = None
    precision: str = "minute"
    liftoff: Optional[int] = None
    scrubbed: Optional[int] = None
    events: List[Event] = field(default_factory=list)
    rocket: Optional[str] = None
    landing_site: Optional[str] = None
    signed: bool = True


@dataclass
class Video:
    id: str
    title: str
    kind: str = "broadcast"
    short: Optional[str] = None
    description: str = "A sample video for testing."
    date: int = 0
    state: Optional[str] = None
    duration: Optional[int] = None
    launch: Optional[str] = None
    moments: Optional[List[Dict[str, object]]] = None
    captions: bool = False
    ended: Optional[int] = None
    listed: bool = True
    fault: Optional[str] = None
    external: Optional[str] = None

    def stream_folder(self) -> Optional[str]:
        if self.state == "live" or self.ended is not None:
            return "live"
        return "replay" if self.duration is not None else None

    def has_stream(self) -> bool:
        return self.stream_folder() is not None


@dataclass
class State:
    scenario: str
    base: int
    videos: List[Video] = field(default_factory=list)
    launches: List[Launch] = field(default_factory=list)
    streams: List[Tuple[str, str]] = field(default_factory=list)
    launchfile: bool = True
    down: bool = False
    hang: bool = False
    split: bool = False
    frozen: Optional[Tuple["State", int]] = None

    def at(self, offset: int) -> int:
        return self.base + offset

    def published(self, now: int) -> Tuple["State", int]:
        return self.frozen if self.frozen else (self, now)

    def video(self, video_id: str) -> Optional[Video]:
        return next((v for v in self.videos if v.id == video_id), None)

    def launch(self, launch_id: str) -> Optional[Launch]:
        return next((x for x in self.launches if x.id == launch_id), None)
