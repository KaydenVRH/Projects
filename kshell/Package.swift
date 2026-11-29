// swift-tools-version: 6.0
import PackageDescription

// The executable carries an Info.plist in its __TEXT segment: it has no bundle,
// and macOS reads the bundle id and the calendar-access reason from there.
let infoPlist = Context.packageDirectory + "/Support/Info.plist"

let package = Package(
    name: "kshell",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "kshell", targets: ["kshell"]),
        .library(name: "KShellCore", targets: ["KShellCore"]),
    ],
    dependencies: [
        .package(url: "https://github.com/LebJe/TOMLKit.git", from: "0.6.0"),
    ],
    targets: [
        .target(
            name: "KShellCore",
            dependencies: [
                .product(name: "TOMLKit", package: "TOMLKit"),
            ],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "kshell",
            dependencies: ["KShellCore"],
            swiftSettings: [.swiftLanguageMode(.v5)],
            linkerSettings: [
                .unsafeFlags(["-Xlinker", "-sectcreate", "-Xlinker", "__TEXT", "-Xlinker", "__info_plist",
                              "-Xlinker", infoPlist]),
            ]
        ),
        .testTarget(
            name: "KShellCoreTests",
            dependencies: ["KShellCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
