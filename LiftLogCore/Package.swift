// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "LiftLogCore",
  platforms: [.iOS(.v17), .macOS(.v14)],
  products: [
    .library(name: "JournalKit", targets: ["JournalKit"]),
    .library(name: "Training", targets: ["Training"]),
    .library(name: "Nutrition", targets: ["Nutrition"]),
  ],
  targets: [
    .target(name: "Training"),
    .target(name: "Nutrition"),
    .target(name: "JournalKit", dependencies: ["Training", "Nutrition"]),
    .testTarget(name: "LiftLogTests", dependencies: ["Training", "Nutrition", "JournalKit"]),
  ]
)
