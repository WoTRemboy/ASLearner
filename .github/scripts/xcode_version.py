"""Generate version keys for Xcode's Info.plist processing before signing."""

import os
from pathlib import Path

from version import at_commit, git, versions


def local_version():
    history = versions()
    tagged = {item.sha for item in history}
    commits = git("rev-list", "--first-parent", "HEAD").splitlines()
    for sha in commits:
        if sha in tagged:
            result = at_commit(history, sha)
            if sha != commits[0] and git("branch", "--show-current") in ("test", "main"):
                print(f"warning: HEAD has no local version tag. Using {result.tag}. "
                      "After Actions finishes, run git fetch origin --tags and build again.")
            return result
    return None


def main():
    version = local_version() if Path(".git").exists() else None
    if version:
        marketing, build = version.marketing, str(version.build)
        print(f"ASLearner {version.tag} (build {build}) from {version.sha[:12]}")
    else:
        marketing, build = "$(MARKETING_VERSION)", "$(CURRENT_PROJECT_VERSION)"
        print("warning: No version tag in local history. Using the Xcode defaults.")

    output = Path(os.environ["SCRIPT_OUTPUT_FILE_0"])
    content = (f"#define ASLEARNER_VERSION {marketing}\n"
               f"#define ASLEARNER_BUILD {build}\n")
    if not output.exists() or output.read_text() != content:
        output.write_text(content)


if __name__ == "__main__":
    main()
