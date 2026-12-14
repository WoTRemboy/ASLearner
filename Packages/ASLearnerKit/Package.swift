// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "ASLearnerKit",
    // Native SwiftPM builds of LearningDomain need Swift concurrency.
    platforms: [.iOS(.v26), .macOS(.v10_15)],
    products: [
        .library(name: "LearningFeature", targets: ["LearningFeature"]),
        .library(name: "QuizGeneration", targets: ["QuizGeneration"]),
        .library(name: "LearningDomain", targets: ["LearningDomain"]),
        .library(name: "LearningProgress", targets: ["LearningProgress"]),
        .library(name: "PracticeFeature", targets: ["PracticeFeature"]),
        .library(name: "InformationScreens", targets: ["InformationScreens"])
    ],
    targets: [
        .target(name: "LearningFeature", dependencies: ["LearningDomain", "InformationScreens", "PracticeFeature"]),
        .testTarget(name: "LearningFeatureTests", dependencies: ["LearningFeature", "LearningDomain", "PracticeFeature"]),
        .target(name: "QuizGeneration", dependencies: ["LearningDomain"]),
        .testTarget(name: "QuizGenerationTests", dependencies: ["QuizGeneration", "LearningDomain"]),
        .target(name: "LearningDomain"),
        .testTarget(name: "LearningDomainTests", dependencies: ["LearningDomain"]),
        .target(name: "LearningProgress", dependencies: ["LearningDomain"]),
        .testTarget(name: "LearningProgressTests", dependencies: ["LearningProgress", "LearningDomain"]),
        .target(name: "PracticeFeature", dependencies: ["LearningDomain", "InformationScreens"]),
        .testTarget(name: "PracticeFeatureTests", dependencies: ["PracticeFeature", "LearningDomain", "InformationScreens"]),
        .target(name: "InformationScreens"),
        .testTarget(name: "InformationScreensTests", dependencies: ["InformationScreens"])
    ]
)
