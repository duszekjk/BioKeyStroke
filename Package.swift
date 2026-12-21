// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "BioKeyStroke", platforms: [.macOS(.v14)], products: [.executable(name: "BioKeyStroke", targets: ["BioKeyStroke"])], targets: [.executableTarget(name: "BioKeyStroke")])
