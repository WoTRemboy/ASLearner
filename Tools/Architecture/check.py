"""Check the production edges in the architecture diagram, SwiftPM, Xcode and Swift imports."""
import json
import re
import subprocess
from graphlib import CycleError, TopologicalSorter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
KIT = ROOT / "Packages/ASLearnerKit"
UI_TARGETS = {"LearningFeature", "PracticeFeature", "InformationScreens"}
EXPECTED = {
    "App": {"LearningFeature", "PracticeFeature", "LearningDomain", "LearningProgress", "QuizGeneration"},
    "LearningFeature": {"InformationScreens", "PracticeFeature", "LearningDomain"},
    "PracticeFeature": {"InformationScreens", "LearningDomain"},
    "LearningProgress": {"LearningDomain"},
    "QuizGeneration": {"LearningDomain"},
    "InformationScreens": set(),
    "LearningDomain": set(),
}
LIBRARIES = EXPECTED.keys() - {"App"}


def check_edges(label, graph):
    errors = []
    try:
        TopologicalSorter(graph).prepare()
    except CycleError as error:
        errors.append(f"{label} cycle: {' -> '.join(error.args[1])}")
    for source in sorted(EXPECTED.keys() | graph.keys()):
        expected = EXPECTED.get(source, set())
        actual = graph.get(source, set())
        for target in sorted(expected - actual):
            errors.append(f"{label} missing edge: {source} -> {target}")
        for target in sorted(actual - expected):
            errors.append(f"{label} forbidden edge: {source} -> {target}")
    return errors


def documented_edges():
    markdown = (ROOT / "Docs/Architecture.md").read_text()
    graph = {}
    for source, target in re.findall(r"(?m)^[ \t]*(\w+)(?:\[[^\n]*?\])?\s*-->\s*(\w+)", markdown):
        graph.setdefault(source, set()).add(target)
    return graph


def package_edges():
    manifest = json.loads(subprocess.check_output(["swift", "package", "dump-package"], cwd=KIT))
    if manifest["dependencies"]:
        raise SystemExit("ASLearnerKit must build without external packages.")
    products = {p["name"] for p in manifest["products"]
                if "library" in p["type"] and p["targets"] == [p["name"]]}
    graph = {}
    for target in manifest["targets"]:
        if target["type"] == "test":
            continue
        name = target["name"]
        if target["type"] != "regular" or name not in products:
            raise SystemExit(f"Expected a Swift library product for {name}.")
        # SwiftPM encodes both a string and .target(name:) with the name at index zero.
        graph[name] = {next(iter(dep.values()))[0] for dep in target["dependencies"]}
    if set(graph) != LIBRARIES or products != LIBRARIES:
        raise SystemExit(f"Expected six library targets and products. "
                         f"Target differences: {sorted(LIBRARIES ^ graph.keys())}. "
                         f"Product differences: {sorted(LIBRARIES ^ products)}.")
    return graph


def app_edges():
    project = ROOT / "ASLearner.xcodeproj/project.pbxproj"
    objects = json.loads(subprocess.check_output(["plutil", "-convert", "json", "-o", "-", project]))["objects"]
    app, = [obj for obj in objects.values() if obj["isa"] == "PBXNativeTarget" and obj["name"] == "ASLearner"]
    kit, = [key for key, obj in objects.items() if obj.get("relativePath") == "Packages/ASLearnerKit"]
    declared = {ref for ref in app["packageProductDependencies"] if objects[ref].get("package") == kit}
    linked = set()
    for phase in app["buildPhases"]:
        if objects[phase]["isa"] == "PBXFrameworksBuildPhase":
            for item in objects[phase]["files"]:
                ref = objects[item].get("productRef")
                if ref and objects[ref].get("package") == kit:
                    linked.add(ref)
    if declared != linked:
        raise SystemExit("Xcode declaration/link mismatch: " +
                         ", ".join(sorted(objects[ref]["productName"] for ref in declared ^ linked)))
    return {objects[ref]["productName"] for ref in linked}


def swift_imports(folder):
    # Inspect imports in every compilation branch, including optional canImport blocks.
    # Use the Swift parser so comments, strings, attributes and scoped imports work.
    source = "\n".join(path.read_text() for path in sorted(folder.rglob("*.swift")))
    source = re.sub(r"(?m)^[ \t]*#(?:if|elseif|else|endif)\b.*$", "", source)
    modules = subprocess.check_output(["swiftc", "-frontend", "-emit-imported-modules", "-"],
                                      input=source, text=True)
    return set(modules.splitlines())


def main():
    declared = package_edges()
    declared["App"] = app_edges()
    imported = {"App": swift_imports(ROOT / "ASLearner") & LIBRARIES}
    for name in LIBRARIES:
        frameworks = {"Foundation"}
        if name in UI_TARGETS:
            frameworks.update({"SwiftUI", "Combine"})
        imported[name] = swift_imports(KIT / "Sources" / name) - frameworks

    errors = (check_edges("Docs/Architecture.md", documented_edges()) +
              check_edges("SwiftPM/Xcode", declared) + check_edges("Swift imports", imported))
    if errors:
        raise SystemExit("\n".join(errors))
    print("Verified 12 direct dependencies across ASLearner and six ASLearnerKit libraries.")


if __name__ == "__main__":
    main()
