"""HLS playlists for the looping test video.

The ten media segments in media/ are one continuous clip. A playlist repeats them
for as long as it needs, marks each repeat with a discontinuity, and gives every
segment a program date time of start + 6 s * index.
"""

import sys

sys.dont_write_bytecode = True

from datetime import datetime, timezone
from typing import Optional

SEGMENT_SECONDS = 6
LOOP_SEGMENTS = 10
MIN_LIVE_SEGMENTS = 3


def stamp(epoch: int) -> str:
    moment = datetime.fromtimestamp(epoch, tz=timezone.utc)
    return moment.strftime("%Y-%m-%dT%H:%M:%S.000Z")


def live_count(start: int, now: float, ended_at: Optional[int]) -> int:
    edge = now if ended_at is None else min(now, ended_at)
    return max(MIN_LIVE_SEGMENTS, int((edge - start) // SEGMENT_SECONDS))


def vod_count(duration: int) -> int:
    return -(-duration // SEGMENT_SECONDS)


def segment_file(index: int) -> str:
    return "seg%d.ts" % (index % LOOP_SEGMENTS)


def media_playlist(start: int, count: int, ended: bool, kind: str) -> str:
    lines = [
        "#EXTM3U",
        "#EXT-X-VERSION:6",
        "#EXT-X-TARGETDURATION:%d" % SEGMENT_SECONDS,
        "#EXT-X-MEDIA-SEQUENCE:0",
        "#EXT-X-PLAYLIST-TYPE:" + kind,
        "#EXT-X-INDEPENDENT-SEGMENTS",
    ]
    for index in range(count):
        if index and index % LOOP_SEGMENTS == 0:
            lines.append("#EXT-X-DISCONTINUITY")
        lines.append(
            "#EXT-X-PROGRAM-DATE-TIME:" + stamp(start + SEGMENT_SECONDS * index)
        )
        lines.append("#EXTINF:%d.000," % SEGMENT_SECONDS)
        lines.append("%d.ts" % index)
    if ended:
        lines.append("#EXT-X-ENDLIST")
    return "\n".join(lines) + "\n"


def master_playlist() -> str:
    return (
        "#EXTM3U\n"
        '#EXT-X-STREAM-INF:BANDWIDTH=100000,RESOLUTION=320x180,CODECS="avc1.42c01e,mp4a.40.2"\n'
        "video.m3u8\n"
    )
