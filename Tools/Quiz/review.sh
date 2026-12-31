#!/bin/bash
# Build the course and the real draft validator without linking llama or changing the app.
set -eu
cd "$(dirname "$0")/../.."
if [[ $# != 1 || $1 != /* || -e $1 ]]; then
    echo 'Pass a new, absolute output directory outside the checkout.' >&2
    exit 1
fi

parent=$(cd -P "$(dirname "$1")" && pwd -P)
ancestor=$parent
while [[ $ancestor != / ]]; do
    if [[ $ancestor -ef . ]]; then
        echo 'Keep review files outside this checkout.' >&2
        exit 1
    fi
    ancestor=$(dirname "$ancestor")
done
output="$parent/$(basename "$1")"

shasum -a 256 -c <<'PINS'
19632d86115d394279dc7b17ced4caea9574ac9f55f75ef8e17b2e027170a1cc  Docs/Content/SlovoRegister.md
4df6bd4d3ec5699d8bd19e6537a7f24c0dae7d1bea9fffee92327f08b0cca5dd  Docs/Content/Maya.sha256
b4e2975900b54bbd1a6a08dc5e32f8afd3d238e717c6b9f876be0fc734bf5dd8  ASLearner/Resources/Maya/MayaCredits.txt
PINS
shasum -a 256 --quiet -c Docs/Content/Maya.sha256

build=$(mktemp -d)
trap 'rm -rf "$build"' EXIT
for module in LearningDomain LearningProgress QuizGeneration; do
    xcrun swiftc -I "$build" -emit-module -emit-library -static -module-name "$module" \
        Packages/ASLearnerKit/Sources/"$module"/*.swift -o "$build/lib$module.a"
done
xcrun swiftc -parse-as-library -I "$build" -L "$build" -lQuizGeneration -lLearningProgress -lLearningDomain \
    ASLearner/Models/{GestureModels,GamificationModels}.swift ASLearner/Resources/GestureRepository.swift \
    ASLearner/Services/LocalLLM/{LlamaCppRuntimeProtocol,LocalLLMServiceProtocol,MockLocalLLMService,LlamaCppLocalLLMService}.swift \
    Tools/Quiz/Review.swift -o "$build/review"
"$build/review" "$output"
