// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Samantha",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "Samantha", targets: ["SamanthaApp"]),
    ],
    targets: [
        .target(name: "SamanthaCore"),
        .executableTarget(name: "SamanthaApp", dependencies: ["SamanthaCore"]),
        .testTarget(name: "SamanthaCoreTests", dependencies: ["SamanthaCore"]),
    ]
)
