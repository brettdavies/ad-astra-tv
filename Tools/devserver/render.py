"""The data files a state serves, as they would sit under /v1/."""

import sys

sys.dont_write_bytecode = True

import hashlib
import json
import uuid
from dataclasses import dataclass
from datetime import datetime, timezone
from typing import Dict, List, Optional, Tuple, Union

import photos
from hls import VARIANT
from model import COUNTING_DOWN, Launch, State, Video, iso

MANIFEST_REFRESH = 10
RECENT_SECONDS = 14 * 86_400
NEWEST_BROADCASTS = 20
FIRST_MEDIA_TIMESTAMP = 126_000
Document = Union[dict, str]


@dataclass
class Urls:
    api: str
    media: str


def parse(stamp: str) -> int:
    parsed = datetime.strptime(stamp, "%Y-%m-%dT%H:%M:%SZ")
    return int(parsed.replace(tzinfo=timezone.utc).timestamp())


def stream_url(video: Video, urls: Urls) -> Optional[str]:
    folder = video.stream_folder()
    # An ended broadcast leaves the catalog while its stream stays up.
    if folder is None or video.ended is not None:
        return None
    return video.external or "%s/%s/%s/master.m3u8" % (urls.media, video.id, folder)


def video_entry(state: State, video: Video, urls: Urls) -> dict:
    entry: dict = {"id": video.id, "kind": video.kind, "title": video.title}
    if video.short:
        entry["shortTitle"] = video.short
    entry["description"] = video.description
    entry["date"] = iso(state.at(video.date))
    if video.kind == "broadcast":
        entry["state"] = video.state
    link = stream_url(video, urls)
    if link:
        entry["streamUrl"] = link
    if link and video.duration is not None:
        entry["durationSeconds"] = video.duration
    if video.launch:
        entry["launchId"] = video.launch
    entry["images"] = {
        "wide": "%s/images/%s-wide.jpg" % (urls.api, video.id),
        "small": "%s/images/%s-small.jpg" % (urls.api, video.id),
    }
    if video.moments:
        entry["momentsUrl"] = "%s/videos/%s/moments.json" % (urls.api, video.id)
    if video.captions and link and video.duration is not None:
        entry["captionedStreamUrl"] = "%s/videos/%s/captions/master.m3u8" % (
            urls.api,
            video.id,
        )
    return entry


def planned_fields(state: State, launch: Launch) -> dict:
    if launch.status not in COUNTING_DOWN or launch.planned is None:
        return {}
    return {
        "plannedLiftoffAt": iso(state.at(launch.planned)),
        "plannedPrecision": launch.precision,
    }


def landings_of(launch: Launch, videos: List[Video], urls: Urls) -> List[str]:
    """Titles of the confirmed landings, once a finished Broadcast of the launch is in the list."""
    shown = any(
        v.launch == launch.id and is_finished(v) and stream_url(v, urls) for v in videos
    )
    if launch.status != "lifted-off" or not launch.signed or not shown:
        return []
    return [e.title for e in launch.events if e.kind == "land-catch" and e.confirmed]


def launch_entry(state: State, launch: Launch, urls: Urls, videos: List[Video]) -> dict:
    entry = {"id": launch.id, "title": launch.title}
    if launch.short:
        entry["shortTitle"] = launch.short
    entry["url"] = "%s/launches/%s.json" % (urls.api, launch.id)
    entry.update(planned_fields(state, launch))
    if launch.status == "lifted-off" and launch.signed:
        entry["liftoffSignedOff"] = True
    if launch.rocket:
        entry["rocket"] = launch.rocket
    if launch.landing_site:
        entry["landingSite"] = launch.landing_site
    if launch.status in COUNTING_DOWN:
        entry["photos"] = photos.of_launch(launch.id)
    landings = landings_of(launch, videos, urls)
    if landings:
        entry["landings"] = landings
    return entry


def launch_refresh(state: State, launch: Launch, now: int) -> int:
    if launch.status == "holding":
        return 5
    if launch.status == "scrubbed":
        return (
            5
            if launch.scrubbed is not None and now - state.at(launch.scrubbed) < 600
            else 60
        )
    if launch.status == "scheduled":
        soon = (
            launch.precision == "minute" and state.at(launch.planned or 0) - now <= 900
        )
        return 5 if soon else 60
    since = now - state.at(launch.liftoff or 0)
    if since < 600:
        return 5
    if since < 3600:
        return 30
    return 3600 if since > max((e.at for e in launch.events), default=0) else 60


def event_entry(event, signed: Optional[bool] = None) -> dict:
    entry: dict = {"kind": event.kind, "title": event.title, "at": event.at}
    if signed is not None:
        entry["atSignedOff"] = signed
    if event.kind == "land-catch" and event.confirmed:
        entry["confirmed"] = True
    if event.kind == "land-catch" and event.outcome:
        entry["outcome"] = event.outcome
    if event.before is not None:
        entry["clipBefore"] = event.before
    if event.after is not None:
        entry["clipAfter"] = event.after
    return entry


def launch_file(state: State, launch: Launch, now: int) -> dict:
    doc: dict = {
        "schemaVersion": 1,
        "id": launch.id,
        "generatedAt": iso(now),
        "refreshSeconds": launch_refresh(state, launch, now),
        "status": launch.status,
    }
    doc.update(planned_fields(state, launch))
    flown = launch.status == "lifted-off"
    if flown:
        doc["liftoffAt"] = iso(state.at(launch.liftoff or 0))
        doc["liftoffAtSignedOff"] = launch.signed
    if launch.status in COUNTING_DOWN:
        doc["clockCheckedAt"] = iso(now)
    doc["events"] = [event_entry(e, launch.signed if flown else None) for e in launch.events]
    return doc


def moments_file(video: Video) -> dict:
    return {"schemaVersion": 1, "videoId": video.id, "moments": video.moments}


def caption_files(video: Video, urls: Urls) -> Dict[str, str]:
    span = video.duration or 6
    return {
        "master.m3u8": (
            "#EXTM3U\n"
            '#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="cc",NAME="English",LANGUAGE="en",'
            'DEFAULT=NO,AUTOSELECT=YES,URI="en.m3u8"\n'
            '#EXT-X-STREAM-INF:%s,SUBTITLES="cc"\n'
            "%s/%s/replay/video.m3u8\n" % (VARIANT, urls.media, video.id)
        ),
        "en.m3u8": (
            "#EXTM3U\n#EXT-X-VERSION:6\n#EXT-X-TARGETDURATION:%d\n#EXT-X-PLAYLIST-TYPE:VOD\n"
            "#EXTINF:%d,\nen.vtt\n#EXT-X-ENDLIST\n" % (span, span)
        ),
        "en.vtt": (
            "WEBVTT\nX-TIMESTAMP-MAP=LOCAL:00:00:00.000,MPEGTS:%d\n\n"
            "00:00:04.000 --> 00:00:07.000\nSample caption text.\n"
            % FIRST_MEDIA_TIMESTAMP
        ),
    }


def list_file(
    state: State, now: int, urls: Urls, videos: List[Video], launches: List[Launch]
) -> dict:
    return {
        "schemaVersion": 1,
        "generatedAt": iso(now),
        "refreshSeconds": MANIFEST_REFRESH,
        "videos": [video_entry(state, v, urls) for v in videos],
        "launches": [launch_entry(state, x, urls, videos) for x in launches],
    }


def launches_for(state: State, videos: List[Video], flown: bool) -> List[Launch]:
    named = {v.launch for v in videos}
    return [x for x in state.launches if x.id in named or (x.status == "lifted-off") == flown]


def is_finished(video: Video) -> bool:
    return video.state not in ("live", "upcoming")


def split_videos(state: State, now: int) -> Tuple[List[Video], List[Video]]:
    listed = [v for v in state.videos if v.listed]
    finished = [v for v in listed if is_finished(v)]
    broadcasts = [v for v in finished if v.kind == "broadcast"]
    newest = sorted(broadcasts, key=lambda v: -v.date)[:NEWEST_BROADCASTS]
    keep = {v.id for v in newest}
    keep |= {v.id for v in finished if state.at(v.date) >= now - RECENT_SECONDS}
    return [v for v in listed if not is_finished(v) or v.id in keep], finished


def history_file(state: State, now: int, urls: Urls) -> Tuple[str, dict]:
    finished = split_videos(state, now)[1]
    doc = list_file(state, now, urls, finished, launches_for(state, finished, True))
    content = {key: value for key, value in doc.items() if key != "generatedAt"}
    digest = hashlib.sha256(json.dumps(content, sort_keys=True).encode()).digest()
    return "%s.json" % uuid.UUID(bytes=digest[:16], version=4), doc


def catalog_file(state: State, now: int, urls: Urls) -> dict:
    listed, launches = [v for v in state.videos if v.listed], state.launches
    if state.split:
        listed = split_videos(state, now)[0]
        launches = launches_for(state, listed, False)
    doc = list_file(state, now, urls, listed, launches)
    if state.split:
        doc["history"] = "%s/history/%s" % (urls.api, history_file(state, now, urls)[0])
    doc["photos"] = "%s/photos.json" % urls.api
    return doc


def files(state: State, now: int, urls: Urls) -> Dict[str, Document]:
    out: Dict[str, Document] = {
        "catalog.json": catalog_file(state, now, urls),
        "photos.json": photos.document(urls.api),
    }
    if state.split:
        name, doc = history_file(state, now, urls)
        out["history/" + name] = doc
    for launch in state.launches:
        out["launches/%s.json" % launch.id] = launch_file(state, launch, now)
    for video in state.videos:
        if video.listed and video.moments:
            out["videos/%s/moments.json" % video.id] = moments_file(video)
        if video.listed and video.captions:
            for name, text in caption_files(video, urls).items():
                out["videos/%s/captions/%s" % (video.id, name)] = text
    return out


def document(state: State, path: str, now: int, urls: Urls) -> Optional[Document]:
    parts = path.split("/")
    if parts == ["catalog.json"]:
        return catalog_file(state, now, urls)
    if parts == ["photos.json"]:
        return photos.document(urls.api)
    if len(parts) == 2 and parts[0] == "launches" and parts[1].endswith(".json"):
        launch = state.launch(parts[1][: -len(".json")])
        return launch_file(state, launch, now) if launch else None
    if len(parts) == 2 and parts[0] == "history" and state.split:
        name, doc = history_file(state, now, urls)
        return doc if parts[1] == name else None
    video = state.video(parts[1]) if len(parts) > 2 and parts[0] == "videos" else None
    if not video or not video.listed:
        return None
    if parts[2:] == ["moments.json"]:
        return moments_file(video) if video.moments else None
    if len(parts) == 4 and parts[2] == "captions" and video.captions:
        return caption_files(video, urls).get(parts[3])
    return None
