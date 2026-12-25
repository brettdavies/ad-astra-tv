import sys

sys.dont_write_bytecode = True

REQUIRED_VIDEO = ("id", "kind", "title", "description", "date", "images")
REQUIRED_IMAGES = ("wide", "small")
REQUIRED_LAUNCH_ENTRY = ("id", "title", "url")
REQUIRED_EVENT = ("kind", "title", "at")
REQUIRED_MOMENT = ("title", "at")
REQUIRED_MOMENTS_FILE = ("schemaVersion", "videoId", "moments")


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
