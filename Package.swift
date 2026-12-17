// swift-tools-version: 6.2
import Foundation
import PackageDescription

// `make test` sets this, so the logic tests need neither the speech library nor its models.
let logicOnly = ProcessInfo.processInfo.environment["SAMANTHA_LOGIC_ONLY"] == "1"

let package = Package(
    name: "Samantha",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "SamanthaCore"),
        .target(name: "SamanthaBrain", dependencies: ["SamanthaCore"]),
        .target(name: "SamanthaControl", dependencies: ["SamanthaCore"]),
        .target(name: "SamanthaSession", dependencies: ["SamanthaCore", "SamanthaBrain"]),
        // Made-up windows for tests. Not part of the app.
        .target(name: "SamanthaTesting", dependencies: ["SamanthaCore"]),
        .testTarget(name: "SamanthaCoreTests", dependencies: ["SamanthaCore", "SamanthaTesting"]),
        .testTarget(name: "SamanthaBrainTests", dependencies: ["SamanthaBrain"]),
        .testTarget(name: "SamanthaControlTests", dependencies: ["SamanthaControl"]),
        .testTarget(name: "SamanthaSessionTests", dependencies: ["SamanthaSession"]),
    ],
    swiftLanguageModes: [.v6]
)

if !logicOnly {
    package.products += [
        .executable(name: "Samantha", targets: ["Samantha"]),
        .executable(name: "samantha-bench", targets: ["samantha-bench"]),
        .executable(name: "FixtureApp", targets: ["FixtureApp"]),
    ]
    package.dependencies += [
        // Version 0.18.7, pinned by commit. Speaker separation is left out: Samantha doesn't use it.
        .package(
            url: "https://github.com/FluidInference/FluidAudio.git",
            revision: "a4a2679591e9c9c2fa73c417f60c5cdc1930bdfb", traits: ["TTS", "NemoTextProcessing"]),
    ]
    package.targets += [
        .target(
            name: "SamanthaSpeech",
            dependencies: ["SamanthaCore", .product(name: "FluidAudio", package: "FluidAudio")]),
        .target(name: "SamanthaApp", dependencies: ["SamanthaCore", "SamanthaBrain", "SamanthaControl", "SamanthaSession", "SamanthaSpeech"]),
        .testTarget(name: "SamanthaAppTests", dependencies: ["SamanthaApp"]),
        .executableTarget(name: "Samantha", dependencies: ["SamanthaApp"]),
        // A dummy app for the end-to-end test, with controls that send, delete and pay. Nothing in it is real.
        .executableTarget(name: "FixtureApp"),
        .executableTarget(
            name: "samantha-bench",
            dependencies: ["SamanthaCore", "SamanthaBrain", "SamanthaControl", "SamanthaSession", "SamanthaSpeech", "SamanthaApp", "SamanthaTesting"]),
    ]
}
