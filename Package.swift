// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "VKPatchStudio", platforms: [.macOS(.v13)], products: [.executable(name: "VKPatchStudio", targets: ["VKPatchStudio"])], targets: [.target(name: "PatchCore"), .executableTarget(name: "VKPatchStudio", dependencies: ["PatchCore"]), .testTarget(name: "PatchCoreTests", dependencies: ["PatchCore"])])
