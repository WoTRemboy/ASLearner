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
ef629bffdb3a265de9a6f078ca21357d0813b091e413f3864698b3c26baee042  Docs/Content/SlovoRegister.md
199bfa213c64e65384859ae66b7a2666b52f5d8991ab7bd0d97e3d0d3daf0482  Docs/Content/Maya.sha256
5cffd71328d02c1d48ecaacc3cc5506ec16f4984b85c42f197cbc6eaa3338fa7  ASLearner/Resources/Maya/MayaCredits.txt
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
