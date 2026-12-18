"""Tests hors ligne du lecteur de musique (rmpc/player.py), sans accès à MPD ni à la bibliothèque personnelle."""
import curses
import json
import sys
import threading
import unittest
from pathlib import Path
from unittest.mock import Mock, call, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "files/rmpc"))
import player


def tracks(ids):
    return [{"id": i, "title": i.upper(), "channel": ""} for i in ids]


class PlaylistTests(unittest.TestCase):
    def setUp(self):
        library = {"tracks": tracks("abcd"), "playlists": [
            {"id": "p", "title": "Mix", "tracks": list("bcab")},
            {"id": "q", "title": "Vide", "tracks": []},
        ]}
        with patch.object(player, "load", return_value=library):
            self.app = player.App(None)
        self.app.start = Mock()
        self.app.key("\t")

    def test_expand_and_collapse_without_playing(self):
        app = self.app
        app.key("\r")
        self.assertEqual([detail for _, detail in app.items()], [None, "1. B", "2. C", "3. A", None])
        app.key(curses.KEY_DOWN)
        app.key(curses.KEY_ENTER)
        self.assertEqual((app.sel, len(app.items())), (0, 2))
        app.start.assert_not_called()

    def test_keyboard_playback(self):
        app = self.app
        app.key("\x10")
        app.start.assert_called_once_with("Mix", tracks("bca"), False)
        app.key("\r")
        app.key("\n")
        app.key("\x12")
        app.start.assert_called_with("Mix", tracks("bca"), True)
        app.key("\t")
        app.key("\r")
        app.start.assert_called_with("Library", tracks("abcd"))

    def test_ctrl_r_starts_from_active_tab_even_when_shuffle_is_on(self):
        app = self.app
        app.st = {"state": "play", "random": "1"}
        app.mpd = Mock()
        app.key("\x12")
        app.key("\t")
        app.key(curses.KEY_DOWN)
        app.key("\x12")
        self.assertEqual(app.start.call_args_list, [
            call("Mix", tracks("bca"), True),
            call("Library", tracks("abcd"), True),
        ])
        app.mpd.assert_not_called()

    def test_ctrl_r_without_selection_does_not_change_queue(self):
        app = self.app
        app.mpd = Mock()
        app.key("z")
        app.key("\x12")
        app.key("\t")
        app.lib["tracks"] = []
        app.key("\x12")
        app.start.assert_not_called()
        app.mpd.assert_not_called()

    def test_playlist_import_does_not_play(self):
        data = {"_type": "playlist", "id": "new", "entries": tracks("aba")}
        result = Mock(returncode=0, stdout=json.dumps(data))
        with patch.object(player.subprocess, "run", return_value=result), \
             patch.object(player, "load", return_value=self.app.lib), patch.object(player, "save"):
            self.app._imp("https://example.org")
        self.app.start.assert_not_called()
        self.assertEqual(self.app.lib["playlists"][-1]["tracks"], ["a", "b"])


class QueueTests(unittest.TestCase):
    def setUp(self):
        self.c = Mock(spec=player.MPDClient)
        self.c.addid.side_effect = ["0", "1", "2"]
        self.files = {i: i + ".webm" for i in "abc"}
        self.enterContext(patch.object(player, "cached_files", return_value=self.files))

    def test_shuffle_once_per_track(self):
        with patch.object(player.random, "randrange", return_value=1):
            player.fill_queue(self.c, {"tracks": tracks("abac"), "shuffle": True})
        calls = self.c.method_calls
        self.assertCountEqual(self.c.addid.call_args_list, [call("yt/" + f) for f in self.files.values()])
        self.assertEqual(self.c.addid.call_args_list[0], call("yt/b.webm"))
        self.assertIn(call.cmd("single", 0), calls)
        self.assertIn(call.cmd("consume", 0), calls)
        self.assertEqual(self.c.repeat.call_args_list, [call(0), call(1)])
        self.assertEqual(calls[-3:], [call.playid("0"), call.random(1), call.repeat(1)])

    def test_delayed_download(self):
        del self.files["b"]
        started = threading.Event()
        self.c.playid.side_effect = lambda sid: started.set()
        self.c.status.return_value = {"state": "play"}

        def download(tid):
            self.assertTrue(started.wait(timeout=2))
            self.c.repeat.assert_called_once_with(0)
            return tid + ".webm"

        with patch.object(player, "download", download):
            player.fill_queue(self.c, {"tracks": tracks("abc"), "shuffle": False})
        self.assertEqual(self.c.addid.call_args_list, [call(f"yt/{i}.webm") for i in "abc"])
        self.c.playid.assert_called_once_with("0")
        self.c.random.assert_called_with(0)
        self.c.repeat.assert_called_with(1)

    def test_missing_track_never_loops_the_only_result(self):
        with patch.object(player, "download", return_value=None):
            player.fill_queue(self.c, {"tracks": tracks("ad"), "shuffle": True})
        self.c.playid.assert_called_once_with("0")
        self.c.repeat.assert_called_once_with(0)


if __name__ == "__main__":
    unittest.main()
