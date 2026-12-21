// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ShopliveUIKit",
    platforms: [.iOS(.v15)],
    products: [
        .library(name: "ShopliveUIKit", targets: ["ShopliveUIKit"]),
    ],
    dependencies: [
        // Shoplive SDK (binary distribution, public)
        .package(url: "https://github.com/shoplive/shoplive-sdk-ios", from: "3.0.6"),
    ],
    targets: [
        .target(
            name: "ShopliveUIKit",
            dependencies: [
                .product(name: "ShoplivePlayerSDK", package: "shoplive-sdk-ios"),
            ]
        ),
        .testTarget(name: "ShopliveUIKitTests", dependencies: ["ShopliveUIKit"]),
    ]
)
