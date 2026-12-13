"""Plan protected-branch tags and export the exact Xcode settings for a tagged SHA."""

import argparse
from dataclasses import dataclass
import os
from pathlib import Path
import re
import subprocess
from typing import Optional, Tuple


PROJECT = Path("ASLearner.xcodeproj/project.pbxproj")
NUMBER = r"(?:0|[1-9][0-9]*)"
CORE = rf"{NUMBER}\.{NUMBER}\.{NUMBER}"
TAG = re.compile(rf"v({CORE})(?:-rc\.([1-9][0-9]*))?")


def git(*args):
    return subprocess.check_output(["git", *args], text=True).strip()


@dataclass(frozen=True)
class Version:
    core: Tuple[int, int, int]
    candidate: Optional[int]
    build: int
    sha: str

    @property
    def marketing(self):
        return ".".join(map(str, self.core))

    @property
    def tag(self):
        suffix = f"-rc.{self.candidate}" if self.candidate else ""
        return f"v{self.marketing}{suffix}"

    def xcconfig(self):
        return (f"// {self.tag} at {self.sha}\n"
                f"MARKETING_VERSION = {self.marketing}\n"
                f"CURRENT_PROJECT_VERSION = {self.build}\n")


def numeric(value):
    return tuple(map(int, value.split(".")))


def versions():
    # One Git process for the whole ledger. The baseline also contains "(build 1)".
    fmt = "%(refname:strip=2)%09%(*objectname)%09%(subject)"
    rows = git("for-each-ref", "--format=" + fmt, "refs/tags/v*")
    result = []
    for row in rows.splitlines():
        name, _, details = row.partition("\t")
        match = TAG.fullmatch(name)
        if not match:
            continue
        sha, _, subject = details.partition("\t")
        build = re.search(r"\(build ([1-9][0-9]*)\)", subject)
        if not sha or not build:
            raise ValueError(f"Expected an annotated {name} with a build number")
        result.append(Version(numeric(match[1]), int(match[2]) if match[2] else None,
                              int(build[1]), sha))
    return result


def at_commit(history, sha):
    matches = [item for item in history if item.sha == sha]
    if len(matches) > 1:
        raise ValueError(f"Ambiguous version tags on {sha}")
    return matches[0] if matches else None


def setting(key, pattern):
    values = set(re.findall(rf"^\s*{key}\s*=\s*([^;]+);", PROJECT.read_text(), re.M))
    if len(values) != 1 or not re.fullmatch(pattern, next(iter(values))):
        raise ValueError(f"Expected one consistent numeric value for {key}")
    return values.pop()


def plan(branch, history, sha):
    if branch not in ("test", "main"):
        raise ValueError("Only test and main have version channels")
    existing = at_commit(history, sha)
    if existing:
        if bool(existing.candidate) != (branch == "test"):
            raise ValueError("This commit is already tagged on the other channel")
        return existing

    stable = max((v for v in history if not v.candidate),
                 key=lambda v: v.core, default=None)
    if not stable:
        raise ValueError("Missing stable baseline. Fetch all tags before versioning")
    build = max(max(v.build for v in history),
                int(setting("CURRENT_PROJECT_VERSION", r"[1-9][0-9]*"))) + 1

    if branch == "test":
        latest = max((v for v in history if v.candidate), key=lambda v: v.build,
                     default=None)
        if latest and git("merge-base", latest.sha, sha) != latest.sha:
            raise ValueError("This untagged revision predates or diverges from the latest candidate")
        major, minor, patch = stable.core
        # A reviewed Xcode version increase can opt into a minor or major series.
        floor = numeric(setting("MARKETING_VERSION", CORE))
        core = max((major, minor, patch + 1), floor, *(v.core for v in history))
        previous = max((v.candidate for v in history if v.core == core and v.candidate),
                       default=0)
        return Version(core, previous + 1, build, sha)

    parents = git("show", "-s", "--format=%P", sha).split()
    if len(parents) != 2 or parents[0] != stable.sha:
        raise ValueError("Use a merge commit on top of the latest stable main tag")
    source = parents[1]
    candidate = at_commit(history, source)
    if not candidate or not candidate.candidate or candidate.core <= stable.core:
        raise ValueError("Promotion needs a newer tagged test candidate")
    if source not in git("rev-list", "--first-parent", "origin/test").splitlines():
        raise ValueError("The candidate must belong to the test branch")
    if git("rev-parse", source + "^{tree}") != git("rev-parse", sha + "^{tree}"):
        raise ValueError("Promotion changed the tested tree")
    return Version(candidate.core, None, build, sha)


def publish(version, history):
    if version in history:
        return
    git("-c", "user.name=github-actions[bot]",
        "-c", "user.email=41898282+github-actions[bot]@users.noreply.github.com",
        "tag", "-a", version.tag, version.sha,
        "-m", f"ASLearner {version.tag} (build {version.build})")
    ref = "refs/tags/" + version.tag
    git("push", "--no-follow-tags", "origin", f"{ref}:{ref}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=["preview", "publish", "export"])
    parser.add_argument("--branch", choices=["test", "main"])
    args = parser.parse_args()
    sha = git("rev-parse", "HEAD")
    history = versions()
    if args.command == "export":
        version = at_commit(history, sha)
        if not version:
            parser.error("HEAD has no ASLearner version tag")
    else:
        if not args.branch:
            parser.error("Specify the destination branch")
        version = plan(args.branch, history, sha)
        if args.command == "publish":
            if (os.getenv("GITHUB_EVENT_NAME") != "push"
                    or os.getenv("GITHUB_REF") != "refs/heads/" + args.branch
                    or os.getenv("GITHUB_SHA") != sha):
                parser.error("Publishing requires a matching protected branch push")
            publish(version, history)
            with open(os.environ["GITHUB_STEP_SUMMARY"], "a") as summary:
                summary.write(f"### {version.tag} · build {version.build}\n\nCommit {sha}\n")
    print(version.xcconfig(), end="")


if __name__ == "__main__":
    main()
