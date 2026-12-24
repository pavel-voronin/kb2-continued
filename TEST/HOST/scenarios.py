"""Compose real game modules in DOS; freeze current continued, never a reference."""

import argparse
from concurrent.futures import ThreadPoolExecutor
import re
import hashlib
import json
from pathlib import Path
import shutil
import subprocess

from config import ROOT, WORK, limit_host_cpu
from prepare import resources, write


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def dependencies(build_log, sources):
    # /B rebuilds the full uses graph. Cross-check the compiler listing
    # against the emitted TPUs and fall back to all inputs on unknown output.
    units = {p.with_suffix(".PAS").name for p in (build_log.parent / "CODE").glob("*.TPU")}
    listed = set(re.findall(r"(?im)^([a-z0-9_]+\.PAS)\(\d+\)", build_log.read_text(encoding="cp866").upper()))
    if not units or not units <= listed or not units <= sources.keys():
        return sorted(sources)
    return sorted(listed & sources.keys())


def fingerprint(inputs, sources, names):
    # Include the directory listing to detect added or removed units.
    return hashlib.sha256(json.dumps(
        [inputs, sorted(sources), [(name, sha(sources[name])) for name in names]]
    ).encode()).hexdigest()


def scenario(name, folder, artwork, inputs, sources):
    source = ROOT / "TEST/SCENARIOS" / (name + ".PAS")
    inputs = [*inputs, sha(source)]
    target = folder / name
    cache = target / "CACHE.json"
    prior = json.loads(cache.read_text()) if cache.exists() else {}
    names = prior.get("dependencies")
    if (names and set(names) <= sources.keys()
            and prior.get("inputs") == fingerprint(inputs, sources, names)
            and prior.get("artifacts") and all(
                (target / path).is_file() and sha(target / path) == digest
                for path, digest in prior["artifacts"].items()
            )):
        return prior, True

    code, data = target / "CODE", target / "DATA"
    code.mkdir(parents=True, exist_ok=True)
    data.mkdir(parents=True, exist_ok=True)
    # A removed unit must not be resolved from a previous build.
    for path in code.glob("*.PAS"):
        if path.name != source.name and path.name not in sources:
            path.unlink()
            path.with_suffix(".TPU").unlink(missing_ok=True)
    for path in sources.values():
        shutil.copy2(path, code / path.name)
    shutil.copy2(source, code / source.name)
    shutil.copytree(artwork, data, dirs_exist_ok=True)
    ok = target / "DONE.OK"
    ok.unlink(missing_ok=True)
    write(target / "RUN.BAT", f"""@echo off
cd CODE
..\\..\\..\\..\\PASCAL\\TPC.EXE {name}.PAS /B /L /DSTRUCTURED > ..\\BUILD.LOG
if errorlevel 1 goto failed
cd ..\\DATA
..\\CODE\\{name}.EXE /KEEP
if errorlevel 1 goto failed
echo OK>..\\DONE.OK
:failed
""")
    subprocess.run([
        "pwsh", "-NoProfile", "-File", str(ROOT / "TEST/HOST/dos.ps1"),
        "-Work", str(WORK), "-ConfigName", name, "-Core", "normal", "-Cycles", "fixed 3000",
        "-Commands", f"cd UNIT\\SCENES\\{name}\ncall RUN.BAT",
    ], check=True)
    if not ok.exists():
        log = target / "BUILD.LOG"
        detail = log.read_bytes().decode("cp866") if log.exists() else "no build log"
        raise RuntimeError(f"{name}: scenario failed; see {target}\n{detail}")
    if name == "WORLD":
        files = [data / f"{prefix}{level}.DAT" for level in range(4) for prefix in "LR"]
        for level in range(4):
            original, loaded = (data / f"{p}{level}.DAT" for p in "LR")
            if original.read_bytes() != loaded.read_bytes() or original.stat().st_size != 27729 + 34:
                raise AssertionError("Campaign did not survive save/load: " + str(level))
            extension = loaded.read_bytes()[27729:]
            assert extension[:6] == b"KB2V\x01\x05"
            assert not any(extension[6:24])
            assert sum(b.bit_count() for b in extension[24:29]) <= 1
            assert sum(b.bit_count() for b in extension[29:34]) == 1
            assert max(extension[6:]) <= 31
        log = data / "REGRESS.LOG"
        if "PASS" not in log.read_text():
            raise AssertionError("World scenario did not finish")
    else:
        files = [data / "TACTIC.BIN"]
        log = data / "TACTIC.LOG"
        if "16200 strikes, 112 targets, 20 selections, 12 AI phases" not in log.read_text():
            raise AssertionError("Incomplete combat scenario")
    observed = {p.name: dict(bytes=p.stat().st_size, sha256=sha(p)) for p in files}
    artifacts = {str(p.relative_to(target)): sha(p) for p in [*files, log, code / (name + ".EXE")]}
    names = dependencies(target / "BUILD.LOG", sources)
    return dict(inputs=fingerprint(inputs, sources, names), dependencies=names,
                observed=observed, artifacts=artifacts), False


def run(record=False):
    limit_host_cpu()
    artwork = resources()
    expected_path = ROOT / "TEST/EXPECT/SCENARIOS.JSON"
    expected = json.loads(expected_path.read_text()) if expected_path.exists() else {}
    folder = WORK / "UNIT/SCENES"
    folder.mkdir(parents=True, exist_ok=True)
    sources = {p.name: p for p in (ROOT / "SRC").glob("*.PAS")}
    inputs = [
        [(p.relative_to(artwork).as_posix(), sha(p)) for p in sorted(artwork.rglob("*")) if p.is_file()],
        sha(ROOT / "PASCAL/TPC.EXE"), sha(ROOT / "PASCAL/TURBO.TPL"),
        sha(Path(__file__)), sha(Path(__file__).with_name("dos.ps1")),
    ]
    results = {}
    with ThreadPoolExecutor(max_workers=2) as pool:
        tasks = {name: pool.submit(scenario, name, folder, artwork, inputs, sources)
                 for name in ("WORLD", "COMBAT")}
    for name, task in tasks.items():
        prior, cached = task.result()
        observed = prior["observed"]
        if name not in expected:
            if not record:
                raise AssertionError("Missing current-continued expectation: " + name)
            expected[name] = observed
            expected_path.write_text(json.dumps(expected, indent=2) + "\n", encoding="ascii")
        if observed != expected[name]:
            raise AssertionError(f"{name}: composed behaviour changed; inspect {folder / name}")
        (folder / name / "CACHE.json").write_text(json.dumps(prior, indent=2), encoding="ascii")
        results[name] = dict(status="pass", cached=cached, observed=observed)
        print("SCENARIO", name, "PASS", "cached" if cached else "DOSBox-X", flush=True)
    (folder / "RESULT.json").write_text(json.dumps(results, indent=2), encoding="ascii")
    return results


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--record", action="store_true", help="Add missing expectations only")
    run(parser.parse_args().record)
