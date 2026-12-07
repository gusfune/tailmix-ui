// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "TailmixUI",
  platforms: [.macOS(.v14)],
  targets: [
    .executableTarget(name: "TailmixUI", path: "Sources/TailmixUI"),
    .testTarget(name: "TailmixUITests", dependencies: ["TailmixUI"]),
  ]
)
