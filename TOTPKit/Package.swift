// swift-tools-version: 5.9
import PackageDescription

// CryptoKit ships with Apple platforms. Linux needs swift-crypto, which has the same API.
#if os(Linux)
let dependencies: [Package.Dependency] = [
    .package(url: "https://github.com/apple/swift-crypto.git", from: "3.0.0")
]
let targetDependencies: [Target.Dependency] = [.product(name: "Crypto", package: "swift-crypto")]
#else
let dependencies: [Package.Dependency] = []
let targetDependencies: [Target.Dependency] = []
#endif

let package = Package(
    name: "TOTPKit",
    platforms: [.iOS(.v15), .macOS(.v12)],
    products: [.library(name: "TOTPKit", targets: ["TOTPKit"])],
    dependencies: dependencies,
    targets: [
        .target(name: "TOTPKit", dependencies: targetDependencies),
        .testTarget(name: "TOTPKitTests", dependencies: ["TOTPKit"])
    ]
)
