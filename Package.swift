// swift-tools-version: 6.2
import Foundation
import PackageDescription

let logicOnly = ProcessInfo.processInfo.environment["SAMANTHA_LOGIC_ONLY"] == "1"

let package = Package(
    name: "Samantha",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "SamanthaCore"),
        .target(name: "SamanthaBrain", dependencies: ["SamanthaCore"]),
        .target(name: "SamanthaControl", dependencies: ["SamanthaCore"]),
        .target(name: "SamanthaSession", dependencies: ["SamanthaCore", "SamanthaBrain"]),
        .target(name: "SamanthaRemote", dependencies: ["SamanthaCore", "SamanthaSession"]),
        .target(name: "SamanthaUpdate", dependencies: ["SamanthaCore"]),
        .target(name: "SamanthaTesting", dependencies: ["SamanthaCore", "SamanthaRemote"]),
        .testTarget(name: "SamanthaCoreTests", dependencies: ["SamanthaCore", "SamanthaTesting"]),
        .testTarget(name: "SamanthaBrainTests", dependencies: ["SamanthaBrain", "SamanthaTesting"]),
        .testTarget(name: "SamanthaControlTests", dependencies: ["SamanthaControl", "SamanthaTesting"]),
        .testTarget(name: "SamanthaSessionTests", dependencies: ["SamanthaSession", "SamanthaTesting"]),
        .testTarget(name: "SamanthaTestingTests", dependencies: ["SamanthaTesting"]),
        .testTarget(name: "SamanthaRemoteTests", dependencies: ["SamanthaRemote", "SamanthaTesting"]),
        .testTarget(name: "SamanthaUpdateTests", dependencies: ["SamanthaUpdate", "SamanthaTesting"]),
    ],
    swiftLanguageModes: [.v6]
)

if !logicOnly {
    package.products += [
        .executable(name: "Samantha", targets: ["Samantha"]),
        .executable(name: "samantha-voice", targets: ["samantha-voice"]),
        .executable(name: "samantha-remote", targets: ["samantha-remote"]),
        .executable(name: "samantha-guard", targets: ["samantha-guard"]),
        .executable(name: "samantha-bench", targets: ["samantha-bench"]),
        .executable(name: "FixtureApp", targets: ["FixtureApp"]),
    ]
    package.dependencies += [
        .package(
            url: "https://github.com/FluidInference/FluidAudio.git",
            revision: "a4a2679591e9c9c2fa73c417f60c5cdc1930bdfb", traits: ["TTS", "NemoTextProcessing"]),
    ]
    package.targets += [
        .target(
            name: "SamanthaSpeech",
            dependencies: ["SamanthaCore", .product(name: "FluidAudio", package: "FluidAudio")]),
        .target(name: "SamanthaApp", dependencies: ["SamanthaCore", "SamanthaBrain", "SamanthaControl", "SamanthaRemote", "SamanthaSession", "SamanthaSpeech", "SamanthaUpdate"]),
        .testTarget(name: "SamanthaAppTests", dependencies: ["SamanthaApp", "SamanthaTesting", "SamanthaUpdate"]),
        .executableTarget(name: "Samantha", dependencies: ["SamanthaApp"]),
        .executableTarget(name: "samantha-voice", dependencies: ["SamanthaSpeech"]),
        .executableTarget(
            name: "samantha-remote", dependencies: ["SamanthaRemote"],
            linkerSettings: [.unsafeFlags(["-Xlinker", "-sectcreate", "-Xlinker", "__TEXT", "-Xlinker", "__info_plist", "-Xlinker", "\(Context.packageDirectory)/Support/Remote-Info.plist"])]),
        .executableTarget(name: "samantha-guard", dependencies: ["SamanthaControl"]),
        .executableTarget(name: "FixtureApp", dependencies: ["SamanthaTesting"]),
        .executableTarget(
            name: "samantha-bench",
            dependencies: ["SamanthaCore", "SamanthaBrain", "SamanthaControl", "SamanthaSession", "SamanthaSpeech", "SamanthaApp", "SamanthaRemote", "SamanthaTesting"]),
    ]
}
