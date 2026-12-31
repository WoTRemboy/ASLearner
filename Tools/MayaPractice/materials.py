"""Verify the tracked learner assets offline. Optional 1.11 comparison is read-only."""

import argparse
import hashlib
import itertools
import json
from pathlib import Path
import re


ROOT = Path(__file__).resolve().parents[2]
RESOURCES = ROOT / "ASLearner/Resources"
PRACTICE = RESOURCES / "MayaPractice"
STUDY = RESOURCES / "Maya"
CATALOGUE = "MayaPractice.json"
CREDITS = "MayaCredits.txt"
LICENCE = "Slovo-license-ru.pdf"
MOVIES = {f"MayaPractice-{lesson:02}-{sign:02}.mp4"
          for lesson in range(1, 11) for sign in range(1, 6)}
PINS = {
    CATALOGUE: "b848b684c706e950aec939df8b060f922d4fbf52717ddfb1dd191b0c11cbed93",
    CREDITS: "b4e2975900b54bbd1a6a08dc5e32f8afd3d238e717c6b9f876be0fc734bf5dd8",
    LICENCE: "dff3bd7a3341b59c711ece69d8a2ec48bef19db47e27831e6f86626f126780d5",
}
EXPORT_PIN = "313c24e660a76fb46ddeba8820226f9e0c7b3d49e965673b63e1052bb70ecc4a"
PROFILE_PIN = "7f8fdb10b9e37fcdb128c6d0a8fb019d5f1c5e7db91c887051b7005c6d77b300"


def read(root, name):
    path = root / name
    if root.is_symlink() or not path.is_file() or path.resolve() != root.resolve() / name:
        raise ValueError(f"Missing or indirect resource {name}")
    return path.read_bytes()


def checked(root, name, pin):
    data = read(root, name)
    if hashlib.sha256(data).hexdigest() != pin:
        raise ValueError(f"Changed resource {name}")
    return data


def verify(practice=PRACTICE, study=STUDY):
    """Validate exact bytes and order across the two source folders or one app root."""
    if practice != study and {p.name for p in practice.iterdir()} != MOVIES | {CATALOGUE}:
        raise ValueError("The practice folder must contain one catalogue and 50 movies.")
    catalogue = json.loads(checked(practice, CATALOGUE, PINS[CATALOGUE]))
    checked(study, LICENCE, PINS[LICENCE])
    credits = checked(study, CREDITS, PINS[CREDITS]).decode("utf-8")
    records = [tuple(field.strip() for field in line.split("·"))
               for line in credits.splitlines() if line.endswith(".mp4")]
    if len(records) != 50 or len(catalogue["lessons"]) != 10:
        raise ValueError("Expected ten lessons with 50 attributed examples.")

    for i, lesson in enumerate(catalogue["lessons"], 1):
        if len(lesson["signs"]) != 5:
            raise ValueError(f"Expected five signs in lesson {i}")
        for j, sign in enumerate(lesson["signs"], 1):
            label, take, _ = records[(i - 1) * 5 + j - 1]
            name = f"MayaPractice-{i:02}-{j:02}.mp4"
            if label.rstrip("!?").casefold() != sign["label"].casefold():
                raise ValueError(f"Source label mismatch for {name} and {take}")
            movie = checked(practice, name, sign["sha256"])
            if movie[4:8] != b"ftyp":
                raise ValueError(f"Invalid movie {name}")

    # The same takes appear in the course GIFs, with titles and a loop pause.
    gifs = (ROOT / "Docs/Content/Maya.sha256").read_text().splitlines()
    expected = {path: pin for pin, path in (line.split() for line in gifs)}
    paths = {f"ASLearner/Resources/Maya/{take}.gif" for _, take, _ in records}
    if len(gifs) != 50 or len(expected) != 50 or set(expected) != paths:
        raise ValueError("Credit rows differ from the course recording manifest.")
    for path, digest in expected.items():
        checked(study, Path(path).name, digest)
    return catalogue, records


def compare(source, catalogue, records):
    """Check the one-time conversion against all 71 pinned legacy inputs."""
    names = ["Editor.json"] + [
        f"Media/{lesson:02}/{name}"
        for lesson in range(1, 11)
        for name in ["Credits.md", LICENCE, *(f"{j:02}.mp4" for j in range(1, 6))]
    ]
    digest = hashlib.sha256()
    files = {}
    for name in sorted(names):
        data = read(source, name)
        digest.update(name.encode() + b"\0" + hashlib.sha256(data).digest())
        files[name] = data
    if digest.hexdigest() != EXPORT_PIN or hashlib.sha256(files["Editor.json"]).hexdigest() != PROFILE_PIN:
        raise ValueError("Unexpected legacy materials or profile revision.")

    old = json.loads(files["Editor.json"])
    allowed = ("id", "title", "prompts", "signs", "practice")
    lessons = [{key: lesson[key] for key in allowed if key in lesson} for lesson in old["lessons"]]
    if catalogue != {"format": 1, "prompts": old["prompts"], "lessons": lessons}:
        raise ValueError("Learner catalogue differs from the teaching fields in 1.11.")
    for i, lesson in enumerate(lessons, 1):
        prefix = f"Media/{i:02}/"
        if hashlib.sha256(files[prefix + LICENCE]).hexdigest() != PINS[LICENCE]:
            raise ValueError("The original licence must accompany all adaptations.")
        rows = files[prefix + "Credits.md"].decode("utf-8").splitlines()
        bindings = [tuple(field.strip() for field in line.split("|")[1:-1])
                    for line in rows if re.match(r"\| \d\d\.mp4 ", line)]
        for j, sign in enumerate(lesson["signs"], 1):
            name = f"{j:02}.mp4"
            if ((name,) + records[(i - 1) * 5 + j - 1] != bindings[j - 1]
                    or hashlib.sha256(files[prefix + name]).hexdigest() != sign["sha256"]):
                raise ValueError(f"Source binding changed for lesson {i} sign {j}")

    orders = {tuple((slot["answer"], tuple(slot["order"])) for slot in row) for row in old["rows"]}
    triples = list(itertools.permutations(range(5), 3))
    expected = {
        tuple((answer, tuple((omitted + n) % 5 for n in range(1, 5)))
              for answer, omitted in zip(answers, omissions))
        for answers in triples for omissions in triples
        if all(a != o for a, o in zip(answers, omissions))
    }
    if len(orders) != 1920 or expected != orders:
        raise ValueError("Some question choices no longer match the source.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--compare", type=Path, help="optional directory containing the local 1.11 Editor.json")
    args = parser.parse_args()
    try:
        result = verify()
        print("Verified 10 lessons, 50 practice movies, 50 course GIFs, credits and licence.")
        if args.compare:
            compare(args.compare, *result)
            print("Matched the 71 legacy inputs and all 1,920 three-question sets.")
    except (ValueError, OSError, KeyError) as error:
        parser.exit(1, f"error: {error}\n")
