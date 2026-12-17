"""Produce a complete, private KAN-100 export with one Vision stream per process."""

import argparse
import os
import subprocess
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from train import COHORT, SPLIT, check, digest, load_rows, local, read, samples


def assemble(parts, target, rows, count):
    hashes = {}
    for lane in range(count):
        directory = parts / str(lane)
        local(directory)
        expected = {a.source + ".json" for _, a in rows[lane::count]}
        check({f.name for f in directory.iterdir()} == expected)
        for name in sorted(expected):
            source = directory / name
            hashes[source.stem] = digest(read(source, 16 << 20))
            source.rename(target / name)
    # Verify source bindings, timestamps, visibility masks and exact frame counts
    # before committing the manifest and sequence digests to a completion marker.
    check(sum(1 for _ in samples(target, rows, hashes)) == len(rows))
    lines = [COHORT, SPLIT] + sorted(s + " " + h for s, h in hashes.items())
    with (target / "COMPLETE").open("xb") as marker:
        marker.write(digest("\n".join(lines).encode()).encode())


def extract(binary, manifest, videos, target, workers):
    local(manifest.parent)
    local(videos)
    local(target.parent)
    check(binary.is_absolute() and binary.is_file() and not binary.is_symlink())
    check(1 <= workers <= 4)
    rows = load_rows(read(manifest, 2 << 20), COHORT)
    target.mkdir(mode=0o700)
    with tempfile.TemporaryDirectory(dir=target.parent) as scratch:
        def process(lane):
            subprocess.run([binary, manifest, videos, Path(scratch) / str(lane), str(lane), str(workers)],
                           check=True)

        with ThreadPoolExecutor(max_workers=workers) as pool:
            list(pool.map(process, range(workers)))
        assemble(Path(scratch), target, rows, workers)
    print("Development sequences", len(rows), "frames", sum(r["frames"] for r, _ in rows))


if __name__ == "__main__":
    class Parser(argparse.ArgumentParser):
        def error(self, message):
            super().error("Expected a local binary, manifest, videos and a new output directory.")

    parser = Parser(description=__doc__)
    for arg in ("binary", "manifest", "videos", "target"):
        parser.add_argument(arg, type=Path)
    parser.add_argument("--workers", type=int, choices=range(1, 5), default=1)
    os.umask(0o077)
    try:
        extract(**vars(parser.parse_args()))
    except (OSError, ValueError, TypeError, LookupError, ArithmeticError, RecursionError,
            subprocess.CalledProcessError):
        parser.exit(1, "Extraction stopped. Discard incomplete output.\n")
