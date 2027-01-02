# Installation Guide

## Homebrew

```bash
brew install fummicc1/tap/swift-complexity
```

The formula installs a prebuilt binary named `swift-complexity`, for macOS
(arm64, x86_64) and Linux (x86_64, arm64). It includes the index-backed metrics
(`--lcom4`, `--coupling`).

## Release Binaries

Each [GitHub release](https://github.com/fummicc1/swift-complexity/releases)
has a tarball per platform and a Swift Artifact Bundle. The binary inside
the tarballs is named `SwiftComplexityCLI`.

The artifact bundle can also be installed with
`nest install fummicc1/swift-complexity`.

## Build from Source

Prerequisites:

- Swift 6.2 or later
- macOS 14 or later, or Linux

```bash
git clone https://github.com/fummicc1/swift-complexity
cd swift-complexity
swift build --configuration release --traits IndexStore
```

The executable is written to `.build/release/SwiftComplexityCLI`.

`--traits IndexStore` enables the index-backed metrics (`--lcom4`, `--coupling`).
It is off by default so the package builds on platforms where its
`indexstore-db` dependency cannot; a build without it still provides every
syntax-based metric and prints a rebuild hint if an index-backed flag is used.

### Linux

On Linux the trait build needs extra include flags, and `--lcom4` and
`--coupling` need `--toolchain-path` pointing at the Swift toolchain:

```bash
# Using Swiftly-installed toolchain
TOOLCHAIN=~/.local/share/swiftly/toolchains/swift-6.2.2-RELEASE
swift build --traits IndexStore \
  -Xcxx -I${TOOLCHAIN}/usr/lib/swift \
  -Xcxx -I${TOOLCHAIN}/usr/lib/swift/Block
.build/debug/SwiftComplexityCLI Sources --lcom4 \
  --index-store-path .build/debug/index/store \
  --toolchain-path ${TOOLCHAIN}
```

With Swift 6.4 or later, pass `--index-store-path .build/out`: see
[Index store location](usage.md#index-store-location).

## Verification

```bash
swift-complexity --version
```

From a source build:

```bash
.build/release/SwiftComplexityCLI --version
```

## Troubleshooting

### Swift version

The package declares `swift-tools-version: 6.2`. Check yours with
`swift --version`.

### Build failures

Remove the build directory and build again:

```bash
rm -rf .build
swift build
```
