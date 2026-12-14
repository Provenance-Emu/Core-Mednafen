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
            url: "https://github.com/Provenance-Emu/Core-Mednafen/releases/download/v0.1.1/libmednafen.xcframework.zip",
            checksum: "0a09b37df3e43c0fc78824e284400c1c5d2425bd8dce81abd091e6d0378c8e98"
        )
    ]
)
