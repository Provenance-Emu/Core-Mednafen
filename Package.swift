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
            url: "https://github.com/Provenance-Emu/Core-Mednafen/releases/download/v0.1.2/libmednafen.xcframework.zip",
            checksum: "2a5ef1cdabbdb00ac5d4078e2b60d53ae26755fbe4688a6186310f057b0dcaf7"
        )
    ]
)
