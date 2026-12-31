// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "iCleaner",
    platforms: [.macOS(.v14)],
    products: [.library(name: "Moteur", targets: ["Moteur"])],
    targets: [
        .target(name: "Moteur"),
        .executableTarget(name: "iCleaner", dependencies: ["Moteur"]),
        .testTarget(name: "MoteurTests", dependencies: ["Moteur"]),
    ],
    swiftLanguageModes: [.v5]
)
