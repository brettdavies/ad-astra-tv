"""The photo list, filled with one generated test picture under many names."""

import sys

sys.dont_write_bytecode = True

COUNT = 79
FIELDS = (
    "id url credit author licence licenceUrl pageUrl changes pictured takenMonth"
).split()


def photo_id(n: int) -> str:
    return "photo-%02d" % n


def of_launch(launch_id: str) -> list:
    """Three photos, in an order that is not the list's."""
    first = 1 + sum(launch_id.encode()) % (COUNT - 2)
    return [photo_id(n) for n in (first + 2, first, first + 1)]


def entry(n: int, api: str) -> dict:
    author = "Sample Photographer %d" % (1 + n % 7)
    free = n % 5 != 0
    values = (
        photo_id(n),
        "%s/photos/%s.jpg" % (api, photo_id(n)),
        "Photo: %s%s" % (author, "" if free else ", CC BY 2.0"),
        author,
        "Public domain" if free else "CC BY 2.0",
        None if free else "https://creativecommons.org/licenses/by/2.0",
        "https://pictures.example/wiki/File:Sample%%E2%%80%%99s_Launch_Pad_(%06d).jpg" % n,
        "sky extended" if n % 10 == 0 else "cropped",
        None if n % 26 == 0 else "Sample Mission %d" % (1 + n // 3),
        None if n % 39 == 0 else "20%02d-%02d" % (18 + n % 9, 1 + n % 12),
    )
    return dict(zip(FIELDS, values))


def document(api: str) -> dict:
    return {"schemaVersion": 1, "photos": [entry(n, api) for n in range(1, COUNT + 1)]}
