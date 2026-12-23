#!/usr/bin/env python3
"""Local development server: the data files and test video the app reads.

  python3 -B Tools/devserver/devserver.py --scenario one-live
  curl -s -X POST http://127.0.0.1:8791/control -d '{"golive":"sample-2"}'

Standard library only, and it runs on the Python 3.9 that macOS ships.
"""

import sys

sys.dont_write_bytecode = True

import argparse
import errno
import json
import signal
import time
from pathlib import Path
from typing import List, Optional, Tuple

import controls
import render
import scenarios
import server
from model import State

DEFAULT_PORT = 8791
FILE_URLS = render.Urls(api="https://catalog.example/v1", media="https://video.example")


class UsageError(Exception):
    pass


def port_number(text: str) -> int:
    try:
        port = int(text)
    except ValueError:
        port = 0
    if not 1 <= port <= 65535:
        raise argparse.ArgumentTypeError(
            "%r is not a port; use a number from 1 to 65535" % text
        )
    return port


def epilog() -> str:
    lines = ["scenarios:"]
    lines += [
        "  %-13s %s" % (name, text) for name, (_, text) in scenarios.SCENARIOS.items()
    ]
    lines += [
        "",
        'control actions: POST /control with a JSON body like {"golive":"sample-2"}.',
    ]
    lines += [
        "Several actions in one body apply in order, all or none.",
        "In every scenario but empty, sample-2 is an upcoming broadcast.",
        "IDs are sample-N. The manifest asks the app to refresh every 10 s,",
        "so a test sees a change quickly.",
        "",
    ]
    lines += ["  %-12s %s" % (name, text) for name, text in controls.USAGE.items()]
    return "\n".join(lines)


def parse_args(
    argv: Optional[List[str]],
) -> Tuple[argparse.ArgumentParser, argparse.Namespace]:
    parser = argparse.ArgumentParser(
        prog="devserver.py",
        description="Serve one scenario's data files, test video, and /control.",
        epilog=epilog(),
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument(
        "--scenario",
        default="one-live",
        choices=sorted(scenarios.SCENARIOS),
        metavar="NAME",
        help="what to serve (default: one-live)",
    )
    parser.add_argument(
        "--port",
        type=port_number,
        default=DEFAULT_PORT,
        help="port to listen on (default: %(default)s)",
    )
    parser.add_argument(
        "--bind",
        default="127.0.0.1",
        help="address to listen on; 0.0.0.0 lets an Apple TV connect (%(default)s)",
    )
    parser.add_argument(
        "--write",
        metavar="FOLDER",
        help="write the scenario's files, laid out like /v1/, into FOLDER, then exit "
        "(addresses in them are placeholders; no images or video are written)",
    )
    parser.add_argument(
        "--streams",
        metavar="FILE",
        help='JSON list of {"t": title, "u": address} used instead of the test video',
    )
    args = parser.parse_args(argv)
    if args.write and args.streams:
        parser.error("--write cannot be combined with --streams")
    return parser, args


def read_streams(path: str):
    try:
        return json.loads(Path(path).read_text())
    except FileNotFoundError:
        raise UsageError("--streams: no such file: %s" % path) from None
    except IsADirectoryError:
        raise UsageError("--streams: %s is a folder, not a file" % path) from None
    except OSError as error:
        raise UsageError(
            "--streams: cannot read %s (%s)" % (path, error.strerror)
        ) from None
    except ValueError as error:
        raise UsageError("--streams: %s is not JSON (%s)" % (path, error)) from None


def load_streams(path: str) -> List[Tuple[str, str]]:
    entries = read_streams(path)
    if not isinstance(entries, list) or not entries:
        raise UsageError("--streams: %s must hold a non-empty JSON list" % path)
    for index, entry in enumerate(entries, 1):
        title = entry.get("t") if isinstance(entry, dict) else None
        address = entry.get("u") if isinstance(entry, dict) else None
        if not (
            isinstance(title, str)
            and isinstance(address, str)
            and address.startswith(("http://", "https://"))
        ):
            raise UsageError(
                '--streams: entry %d needs a text "t" and a "u" address starting '
                "with http:// or https://" % index
            )
    return [(entry["t"], entry["u"]) for entry in entries]


def write_files(state: State, folder: str, now: int) -> int:
    target = Path(folder)
    try:
        if target.exists() and any(target.iterdir()):
            sys.stderr.write(
                "devserver: %s is not empty. Pass a new or empty folder.\n" % folder
            )
            return 1
        documents = render.files(state, now, FILE_URLS)
        for rel, doc in documents.items():
            path = target / rel
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(
                json.dumps(doc, indent=2) + "\n" if isinstance(doc, dict) else doc
            )
    except OSError as error:
        sys.stderr.write(
            "devserver: cannot write %s (%s). Pass a new folder you can write to.\n"
            % (folder, error.strerror)
        )
        return 1
    print("wrote %d files to %s" % (len(documents), folder))
    return 0


def example_body(state: State) -> str:
    if state.video("sample-2"):
        return '{"golive":"sample-2"}'
    return '{"scenario":"one-live"}'


def listen_advice(error: OSError, port: int) -> str:
    if error.errno == errno.EADDRINUSE:
        return "Try --port %d, or stop the other server." % (port + 1)
    if error.errno == errno.EACCES:
        return "Ports below 1024 need privileges; try --port %d." % DEFAULT_PORT
    return "--bind takes an address of this Mac, such as 127.0.0.1 or 0.0.0.0."


def serve(state: State, bind: str, port: int) -> int:
    try:
        httpd = server.make_server(server.World(state), bind, port)
    except OSError as error:
        sys.stderr.write(
            "devserver: cannot listen on %s:%d (%s).\n%s\n"
            % (bind, port, error.strerror, listen_advice(error, port))
        )
        return 1
    where = "<this Mac's address>" if bind in ("0.0.0.0", "::") else bind
    print("Serving %s on %s:%d (Ctrl-C stops it)" % (state.scenario, bind, port))
    print("  catalog: http://%s:%d/v1/catalog.json" % (where, port))
    print(
        "  control: curl -s -X POST http://%s:%d/control -d '%s'"
        % (where, port, example_body(state))
    )
    if where != bind:
        print(
            "  Anyone on this network can send /control requests while it listens here."
        )
    sys.stdout.flush()
    signal.signal(signal.SIGTERM, lambda signum, frame: sys.exit(0))
    try:
        httpd.serve_forever()
    except (KeyboardInterrupt, SystemExit):
        pass
    finally:
        httpd.server_close()
    return 0


def main(argv: Optional[List[str]] = None) -> int:
    parser, args = parse_args(argv)
    try:
        streams = load_streams(args.streams) if args.streams else None
    except UsageError as error:
        parser.error(str(error))
    now = int(time.time())
    state = scenarios.build(args.scenario, now, streams)
    if args.write:
        return write_files(state, args.write, now)
    return serve(state, args.bind, args.port)


if __name__ == "__main__":
    sys.exit(main())
