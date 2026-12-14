// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "LlamaRuntime",
    platforms: [.iOS(.v26)],
    products: [.library(name: "llama", targets: ["llama"])],
    targets: [
        .binaryTarget(
            name: "llama",
            url: "https://github.com/ggml-org/llama.cpp/releases/download/b6000/llama-b6000-xcframework.zip",
            checksum: "2689739518e0f7becde5bd86874011f8ec89c30d2d1db40fc35efafdd3174ecb"
        )
    ]
)
