"""Formatting must preserve cache keys; executable changes must not."""

import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from run import signature, lookup, remember
from prepare import instrument, COVERAGE_SLOTS, SLOT_SIZE
from pascal import Pascal
from scenarios import dependencies, fingerprint


def function(source, filename):
    namespace = {}
    exec(compile(source, filename, "exec"), namespace)
    return namespace["f"].__code__


class CacheTests(unittest.TestCase):
    def test_source_line_and_filename_are_not_behavior(self):
        first = function("def f(x): return x+1", "first.py")
        moved = function("\n\n\ndef f(x):\n    return x + 1\n", "moved.py")
        self.assertEqual(signature(first), signature(moved))

    def test_buffered_coverage_matches_immediate_probes(self):
        from cases import ready
        from resources import load, pcx
        from runtime import UnitVM

        vm = UnitVM("RSPACK")
        image = pcx(96, 60)
        vm.fixture()
        ready(vm, load(vm, image))
        buffered = vm.hits.copy()
        point, count = buffered.most_common(1)[0]
        self.assertGreater(count, 128)

        vm.fixture()
        seen = []
        vm.entry_probes[point] = lambda host: seen.append(host.hits[point])
        ready(vm, load(vm, image))
        self.assertEqual(seen, list(range(1, count + 1)))
        self.assertEqual(vm.hits, buffered)

    def test_independent_coverage_slots(self):
        def build(module, statements):
            parser = Pascal(f"program P; begin {statements} end.", module + ".PAS").parse()
            code = instrument(parser, module)
            return code, {p["id"] for p in parser.points}

        self.assertEqual(len(COVERAGE_SLOTS), len(set(COVERAGE_SLOTS)))
        before = build("RSPACK", "Y:=2")
        _, changed = build("KBAPP", "X:=1; X:=2")
        self.assertEqual(before, build("RSPACK", "Y:=2"))
        self.assertTrue(changed.isdisjoint(before[1]))
        _, expanded = build("KBGEN", "X:=1;" * SLOT_SIZE)
        _, adjacent = build("KBGFX", "Y:=2")
        self.assertGreater(len(expanded), SLOT_SIZE)
        self.assertTrue(expanded.isdisjoint(adjacent))
        self.assertTrue(build("KBGEN", "X:=1")[1] <= expanded)

    def test_return_to_previous_result_and_evict_least_recent(self):
        versions = []
        for key in "abc":
            remember(versions, dict(fingerprint=key, result=dict(status="pass")))
        self.assertEqual(lookup(versions, "a")["fingerprint"], "a")
        remember(versions, dict(fingerprint="d", result=dict(status="pass")))
        self.assertIsNone(lookup(versions, "b"))
        self.assertEqual(len(versions), 3)
        versions[0]["result"]["status"] = "fail"
        self.assertIsNone(lookup(versions, "d"))

    def test_scenario_uses_compiler_dependencies(self):
        with TemporaryDirectory() as folder:
            root = Path(folder)
            (root / "CODE").mkdir()
            (root / "CODE/USED.TPU").touch()
            log = root / "BUILD.LOG"
            log.write_text("WORLD.PAS(1)\nUSED.PAS(1)\n")
            sources = {name: root / name for name in ("USED.PAS", "OTHER.PAS")}
            for path in sources.values():
                path.touch()
            names = dependencies(log, sources)
            self.assertEqual(names, ["USED.PAS"])
            original = fingerprint([], sources, names)
            sources["OTHER.PAS"].write_text("changed")
            self.assertEqual(original, fingerprint([], sources, names))
            sources["USED.PAS"].write_text("changed")
            self.assertNotEqual(original, fingerprint([], sources, names))
            log.write_text("incomplete")
            self.assertEqual(dependencies(log, sources), sorted(sources))

    def test_changed_constant_invalidates_key(self):
        first = function("def f(x): return x+1", "same.py")
        changed = function("def f(x): return x+2", "same.py")
        self.assertNotEqual(signature(first), signature(changed))


if __name__ == "__main__":
    unittest.main()
