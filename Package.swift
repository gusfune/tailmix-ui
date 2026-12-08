// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "TailmixUI",
  platforms: [.macOS(.v14)],
  dependencies: [
    .package(url: "https://github.com/getsentry/sentry-cocoa", exact: "9.36.0"),
  ],
  targets: [
    .executableTarget(
      name: "TailmixUI",
      dependencies: [.product(name: "Sentry", package: "sentry-cocoa")],
      path: "Sources/TailmixUI"
    ),
    .testTarget(name: "TailmixUITests", dependencies: ["TailmixUI"]),
  ]
)
