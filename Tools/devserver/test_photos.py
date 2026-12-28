import sys

sys.dont_write_bytecode = True

import unittest

import photos
from support_server import ServerCase


class PhotoTests(ServerCase):
    def test_an_upcoming_launch_names_photos_of_the_list_and_each_has_a_picture(self):
        self.control(scenario="nothing-live")
        catalog = self.catalog()
        listed = self.get_json(catalog["photos"].split(str(self.port), 1)[1])[1]
        self.assertEqual(set(listed["photos"][0]), set(photos.FIELDS))
        by_id = {p["id"]: p for p in listed["photos"]}
        upcoming = [x for x in catalog["launches"] if "plannedLiftoffAt" in x]
        self.assertTrue(upcoming)
        for launch in upcoming:
            for name in launch["photos"]:
                path = by_id[name]["url"].split(str(self.port), 1)[1]
                status, response, data = self.get(path)
                self.assertEqual(status, 200)
                self.assertEqual(response.getheader("Content-Type"), "image/jpeg")
                self.assertTrue(data.startswith(b"\xff\xd8"))


if __name__ == "__main__":
    unittest.main()
