# Core-Mednafen

Static [Mednafen](https://mednafen.github.io) engine for Apple platforms, built
for [Provenance](https://provenance-emu.com), the multi-system emulator for
iPhone, iPad and Apple TV
([App Store](https://apps.apple.com/us/app/provenance-app/id1596862805),
[source](https://github.com/Provenance-Emu/Provenance)). It plays PlayStation,
Sega Saturn, PC Engine / TurboGrafx-16 and CD, PC-FX, Virtual Boy, Game Boy,
Game Boy Advance, NES, Super NES, Neo Geo Pocket, Lynx, WonderSwan and Apple II
games.

Provenance's Swift and Objective-C++ wrappers and its netplay server live in
the Provenance repository. This repository builds only the emulator engine.

## Use

Add `https://github.com/Provenance-Emu/Core-Mednafen.git` at an exact version
and depend on the `libmednafen` product. Headers install under `mednafen/`,
with the engine's own layout, so `#include <mednafen/mednafen.h>` works as it
does inside the engine; `mednafen/config.h` holds the build configuration. The
module (`libmednafen`) is C++ only, for Objective-C++ and Swift with C++
interoperability. Link `c++`, `z` and `iconv`; the module map does this for
you.

| Platform | Minimum OS | Architectures |
| --- | --- | --- |
| iOS | 17 | arm64 device, arm64 and x86_64 simulator |
| tvOS | 17 | arm64 device, arm64 and x86_64 simulator |
| macOS | 14 | arm64 and x86_64 |
| Mac Catalyst | 17 | arm64 and x86_64 |
| visionOS | 1 | arm64 device and simulator |
| watchOS | 9 | arm64_32 device, arm64 and x86_64 simulator |

The host implements Mednafen's driver callbacks (`MDFND_*` in
`mednafen-driver.h`, `state-driver.h` and `netplay-driver.h`).

## Layout

- `mednafen/`: submodule, Provenance's fork of Mednafen
  ([mednafen-git](https://github.com/Provenance-Emu/mednafen-git)), pinned in
  `engine.json`.
- `libchdr/`: submodule, [libchdr](https://github.com/rtissera/libchdr) for
  CHD disc images, with its bundled zstd and LZMA decoders.
- `provenance/config/`: the build configuration (`config.h`) Provenance
  maintains.
- `provenance/glue/`: wrappers that compile two upstream C font tables as C++.
- `engine.json`: source allowlist, compiler flags, exported headers.
- `smoke/main.mm`: test program. It boots a generated NES program through the
  driver API, checks the picture, sound and that a loaded save state replays
  the same frames.

## Build and release

The build and release tooling is shared by every `Core-*` repository and lives
in [Provenance-Emu/.github](https://github.com/Provenance-Emu/.github/tree/main/scripts/core), at the commit
pinned in `.github/workflows/package.yml`.

1. Update the submodules and `engine.json` together.
2. Merge to `master`. **Package XCFramework** builds every slice, links the
   test program for every architecture, runs it on macOS and again as a SwiftPM
   consumer, then releases that exact ZIP as the next patch version.

The release waits five minutes after the merge; a second merge in that time
cancels it and releases both together. A merge that changes only CI, docs or
`smoke/` releases nothing. For a minor or major version, run **Package
XCFramework** by hand on `master` with the tag (`vMAJOR.MINOR.PATCH`); later merges count
up from it. The first release, v0.1.0, needs this once.

The release commit points `Package.swift` at the new archive and carries the
tag. It sits on no branch, so `Package.swift` on `master` keeps naming an older
release; depend on a version tag, not on the branch.

## License

Mednafen is distributed under the GNU GPL version 2 or later; see
`mednafen/COPYING`, which also ships inside the XCFramework. libchdr is
BSD-licensed; see `libchdr/LICENSE.txt`.
