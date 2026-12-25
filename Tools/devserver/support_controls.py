import sys

sys.dont_write_bytecode = True

import render
import scenarios
from test_scenarios import NOW, URLS


def fresh(name="one-live", now=NOW):
    return scenarios.build(name, now)


def files_of(state, now=NOW):
    published, at = state.published(now)
    return render.files(published, at, URLS)


def entry(state, video_id, now=NOW):
    return next(
        v for v in files_of(state, now)["catalog.json"]["videos"] if v["id"] == video_id
    )


def launch_doc(state, launch_id, now=NOW):
    return files_of(state, now)["launches/%s.json" % launch_id]
