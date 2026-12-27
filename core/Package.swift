// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AstolfotokCore",
    platforms: [.macOS(.v13), .iOS(.v15)],
    products: [.library(name: "AstolfotokCore", targets: ["AstolfotokCore"])],
    targets: [.target(name: "AstolfotokCore"), .testTarget(name: "AstolfotokTests", dependencies: ["AstolfotokCore"])]
)
