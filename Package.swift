// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "KeyVaultEditor",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "KeyVaultEditor", targets: ["KeyVaultEditor"])
    ],
    dependencies: [
        .package(url: "https://github.com/AzureAD/microsoft-authentication-library-for-objc", from: "1.3.0")
    ],
    targets: [
        .executableTarget(
            name: "KeyVaultEditor",
            dependencies: [
                .product(name: "MSAL", package: "microsoft-authentication-library-for-objc")
            ],
            resources: [
                .copy("Resources/Monaco")
            ]
        ),
        .testTarget(
            name: "KeyVaultEditorTests",
            dependencies: ["KeyVaultEditor"]
        )
    ]
)
