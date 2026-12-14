// swift-tools-version:6.0
import PackageDescription

// Release manifest. Each release's tag points this at that release's archive and
// checksum (on a commit that sits on no branch), so depend on a version tag, not on
// a branch.
let package = Package(
    name: "Core-Mednafen",
    platforms: [.iOS(.v17), .tvOS(.v17), .macOS(.v14), .macCatalyst(.v17), .visionOS(.v1), .watchOS(.v9)],
    products: [.library(name: "libmednafen", targets: ["libmednafen"])],
    targets: [
        .binaryTarget(
            name: "libmednafen",
            url: "https://github.com/Provenance-Emu/Core-Mednafen/releases/download/v0.1.0/libmednafen.xcframework.zip",
            checksum: "ab2231ea91bbb92f374b94e1050d71fe207fdd283f3990d87c9ce1654d53b88f"
        )
    ]
)
