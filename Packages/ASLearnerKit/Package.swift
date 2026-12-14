// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "ASLearnerKit",
    // Native SwiftPM builds of LearningDomain need Swift concurrency.
    platforms: [.iOS(.v26), .macOS(.v10_15)],
    products: [
        .library(name: "LearningDomain", targets: ["LearningDomain"]),
        .library(name: "InformationScreens", targets: ["InformationScreens"])
    ],
    targets: [
        .target(name: "LearningDomain"),
        .testTarget(name: "LearningDomainTests", dependencies: ["LearningDomain"]),
        .target(name: "InformationScreens"),
        .testTarget(name: "InformationScreensTests", dependencies: ["InformationScreens"])
    ]
)
