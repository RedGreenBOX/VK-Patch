// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "VKPatchStudio", platforms: [.macOS(.v13)], products: [.library(name: "PatchCore", targets: ["PatchCore"]), .executable(name: "VKPatchStudio", targets: ["VKPatchStudio"]), .executable(name: "VKPatchAudit", targets: ["VKPatchAudit"])], targets: [.target(name: "PatchCore"), .executableTarget(name: "VKPatchStudio", dependencies: ["PatchCore"]), .executableTarget(name: "VKPatchAudit", dependencies: ["PatchCore"]), .testTarget(name: "PatchCoreTests", dependencies: ["PatchCore"])])
