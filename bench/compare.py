#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.11"
# dependencies = ["tiktoken==0.12.0"]
# ///
"""Compare the Blood demo with the Swift reference in bench/swift-reference on this machine.

    uv run bench/compare.py                    the working tree against the Swift reference
    uv run bench/compare.py --blood e7c304b    the Blood demo as it was at a commit

Both are copied to a temporary folder, built from clean and run in alternation, so that a busy
moment falls on both. Every figure is a median.

CPU and GPU   Each app's own `--profile`: 600 serialized offscreen frames at 2200 x 1440 with 20,000
              particles, after 60 to warm up. CPU is wall time outside waits for the GPU.
Binary        The size of the stripped, ad hoc signed executable in the app bundle. The linker pads
              each segment to 16 KB, so small changes show only in the sum of its sections.
Tokens        OpenAI's o200k_base encoding, over the sources without comments, blank lines and Metal
              source. The Metal source is checked to be the same text in both. For Blood that is
              package.blood and each file of the root and kit/ that the demo does not build without.
              For Swift it is every file in Sources/.
Clean build   Wall time of each build script, signing included. Blood gets an empty store and no
              object cache. swiftc keeps no state between builds. The precompiled Blood standard
              library, the fetched `objc` package and Clang's cache of SDK modules stay warm.
"""

import argparse
import os
import re
import shutil
import statistics
import subprocess
import tempfile
import time
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import tiktoken

REPO = Path(__file__).resolve().parent.parent
RAW_STRING = re.compile(r'r#".*?"#|#""".*?"""#', re.S)
ENV = {**os.environ, "PATH": f"{Path.home()}/.blood/bin:{os.environ['PATH']}"}


def output(*command, cwd=REPO):
    return subprocess.run(command, cwd=cwd, env=ENV, check=True, capture_output=True, text=True).stdout


def stage_blood(ref, to):
    """The tracked files at `ref`, or as they are now, less the tests, examples and iOS host."""
    if ref:
        names = output("git", "ls-tree", "-r", "--name-only", ref).split()
    else:
        names = output("git", "ls-files", "--cached", "--others", "--exclude-standard").split()
    keep = [n for n in names if n in ("build.sh", "Info.plist", "package.lock")
            or re.fullmatch(r"(kit/)?\w+\.blood", n) and not n.endswith("_tests.blood")]
    for name in keep:
        path = to / name
        path.parent.mkdir(parents=True, exist_ok=True)
        if ref:
            path.write_bytes(subprocess.run(["git", "show", f"{ref}:{name}"], cwd=REPO, check=True,
                                            capture_output=True).stdout)
        elif (REPO / name).exists():
            shutil.copy(REPO / name, path)
    # The manifest names the iOS folder, which is not here. ios/build.sh drops the same line.
    manifest = to / "package.blood"
    manifest.write_text(re.sub(r"\n *unloaded:.*", "", manifest.read_text()))
    drop_unneeded(to)


def builds(folder):
    with tempfile.TemporaryDirectory() as store:
        command = ["blood", "--db", store, "build", "bloodkit.main", "-o", f"{store}/demo"]
        return subprocess.run(command, cwd=folder, env=ENV, capture_output=True).returncode == 0


def drop_unneeded(folder):
    """Remove each source file that the demo builds without, then prove that it does."""
    def spare(name):
        with tempfile.TemporaryDirectory() as copy:
            shutil.copytree(folder, copy, dirs_exist_ok=True)
            (Path(copy) / name).unlink()
            return builds(copy)

    names = [p.relative_to(folder) for p in folder.rglob("*.blood") if p.name != "package.blood"]
    with ThreadPoolExecutor(4) as pool:
        for name, unused in zip(names, pool.map(spare, names)):
            if unused:
                (folder / name).unlink()
    assert builds(folder), "the demo needs one of the files that were dropped"


def metal(app):
    """Every line of Metal source, however it is split between files."""
    found = [s for text in app.sources.values() for s in RAW_STRING.findall(text)]
    return Counter(line for s in found for line in s.strip('r#"').splitlines() if line.strip())


def code_only(text):
    text = RAW_STRING.sub('""', text)
    text = re.sub(r'("(?:\\.|[^"\\\n])*")|//[^\n]*', lambda m: m[1] or "", text)
    return "\n".join(line.rstrip() for line in text.splitlines() if line.strip())


class App:
    def __init__(self, name, root, sources, build):
        self.name, self.root, self.build = name, root, build
        self.sources = {str(p.relative_to(root)): p.read_text() for p in sorted(sources)}
        self.build_seconds, self.cpu, self.gpu = [], [], []

    def time_build(self):
        start = time.perf_counter()
        subprocess.run(self.build, cwd=self.root, env=ENV, check=True, capture_output=True)
        return time.perf_counter() - start

    @property
    def binary(self):
        return next(self.root.glob("build/*.app/Contents/MacOS/bloodkit"))

    @property
    def sections(self):
        """The bytes of every section that takes up room in the file."""
        lines = output("size", "-m", self.binary).splitlines()
        return sum(int(line.split(":")[1].split()[0]) for line in lines
                   if line.startswith("\tSection") and "zerofill" not in line)

    def profile(self):
        """Reads the report on the demo, then stops the app: older ones go on to time a picture."""
        app = subprocess.Popen([self.binary, "--profile"], stderr=subprocess.PIPE, text=True)
        report = ""
        for line in app.stderr:
            report += line
            if line.endswith(" GPU errors\n"):
                break
        app.terminate()
        app.wait()
        app.stderr.close()
        assert "\n0 GPU errors" in report, report
        self.cpu.append(float(re.search(r"([\d.]+) ms CPU/frame", report)[1]))
        self.gpu.append(float(re.search(r"([\d.]+) ms GPU/frame", report)[1]))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--blood", metavar="REF", help="measure the Blood demo at this commit")
    parser.add_argument("--builds", type=int, default=7)
    parser.add_argument("--runs", type=int, default=9)
    parser.add_argument("--files", action="store_true", help="also list the tokens in each file")
    options = parser.parse_args()

    with tempfile.TemporaryDirectory() as scratch:
        blood_root, swift_root = Path(scratch) / "blood", Path(scratch) / "bench/swift-reference"
        blood_root.mkdir()
        stage_blood(options.blood, blood_root)
        shutil.copytree(REPO / "bench/swift-reference", swift_root, ignore=shutil.ignore_patterns("build"))
        shutil.copy(REPO / "Info.plist", scratch)
        blood = App("Blood", blood_root, blood_root.rglob("*.blood"), ["sh", "build.sh", "clean"])
        swift = App("Swift", swift_root, swift_root.glob("Sources/*.swift"), ["sh", "build.sh"])
        apps = [blood, swift]
        assert metal(swift) <= metal(blood), "the Swift reference has Metal source of its own"
        extra = (metal(blood) - metal(swift)).total()

        load = os.getloadavg()[0]
        for app in apps:
            app.time_build()  # Fills the caches that stay warm.
        for i in range(options.builds):
            for app in apps[:: 1 if i % 2 else -1]:
                app.build_seconds.append(app.time_build())
        for i in range(options.runs):
            for app in apps[:: 1 if i % 2 else -1]:
                app.profile()

        encoding = tiktoken.get_encoding("o200k_base")
        count = lambda text: len(encoding.encode(text, disallowed_special=()))
        rows = [
            ("CPU per frame", lambda a: f"{statistics.median(a.cpu):.3f} ms"),
            ("GPU per frame", lambda a: f"{statistics.median(a.gpu):.3f} ms"),
            ("Binary", lambda a: f"{a.binary.stat().st_size:,} bytes"),
            ("Its sections, unpadded", lambda a: f"{a.sections:,} bytes"),
            ("Source tokens", lambda a: f"{sum(count(code_only(t)) for t in a.sources.values()):,}"),
            ("Same, with comments", lambda a: f"{sum(count(RAW_STRING.sub('""', t)) for t in a.sources.values()):,}"),
            ("Clean build", lambda a: f"{statistics.median(a.build_seconds):.2f} s"),
        ]
        chip = output("/usr/sbin/sysctl", "-n", "machdep.cpu.brand_string").strip()
        system = output("sw_vers", "-productVersion").strip()
        print(f"{chip}, macOS {system}, load {load:.1f} before and {os.getloadavg()[0]:.1f} after")
        print(output("blood", "--version", cwd=blood_root).strip())
        print(output("swiftc", "--version").splitlines()[0])
        print(f"Blood at {options.blood or 'the working tree'}, {options.builds} builds, {options.runs} runs")
        print(f"Same Metal source, but for {extra} lines that only Blood has\n")
        print("| Median | Blood | Swift |\n| --- | ---: | ---: |")
        for label, value in rows:
            print(f"| {label} | {value(blood)} | {value(swift)} |")
        for app in apps:
            print(f"\n{app.name} CPU {min(app.cpu):.3f} to {max(app.cpu):.3f} ms, "
                  f"GPU {min(app.gpu):.3f} to {max(app.gpu):.3f} ms, "
                  f"build {min(app.build_seconds):.2f} to {max(app.build_seconds):.2f} s")
            if options.files:
                for name, text in app.sources.items():
                    print(f"{count(code_only(text)):7,}  {name}")


if __name__ == "__main__":
    main()
