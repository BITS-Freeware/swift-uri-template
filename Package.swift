// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "URITemplate",
    platforms: [
        .macOS(.v13),
        .iOS(.v16),
    ],
    products: [
        .library(name: "URITemplate", targets: ["URITemplate"]),
    ],
    targets: [
        .target(name: "URITemplate"),
        .executableTarget(
            name: "URITemplateBenchmark",
            dependencies: ["URITemplate"]
        ),
        .testTarget(
            name: "URITemplateTests",
            dependencies: ["URITemplate"],
            path: "Tests",
            sources: ["URITemplateTests"],
            resources: [.copy("Conformance/uritemplate-test")]
        ),
    ]
)
