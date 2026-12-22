import unittest

from shell.tools.session import plan


class SessionTests(unittest.TestCase):
    def test_match(self):
        old = dict(id=1, app="kitty", pid=42, workspace=10, name="work")
        live = dict(old, workspace=20)
        saved = dict(instance=["a", 1], windows=[old])
        current = dict(instance=["a", 1], windows=[live], spaces=[dict(id=10, name="work")])
        self.assertEqual(list(plan(saved, current)), [(1, 10)])
        live["pid"] = 43
        self.assertEqual(list(plan(saved, current)), [])
        current.update(instance=["b", 2], spaces=[dict(id=30, name="work")])
        self.assertEqual(list(plan(saved, current)), [(1, 30)])
        current["windows"].append(dict(live, id=2))
        self.assertEqual(list(plan(saved, current)), [])
        current["windows"].pop()
        current["spaces"][0]["name"] = None
        self.assertEqual(list(plan(saved, current)), [])

    def test_ambiguous_named_destinations_are_never_used_after_restart(self):
        window = dict(id=1, app="editor", pid=42, workspace=10, name="work")
        old = dict(instance=["a", 1], windows=[window])
        current = dict(instance=["b", 2], windows=[dict(window, workspace=20)],
                       spaces=[dict(id=30, name="work"), dict(id=40, name="work")])
        self.assertEqual(list(plan(old, current)), [])
