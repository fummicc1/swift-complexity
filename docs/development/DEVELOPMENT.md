# Development Guide

## Prerequisites

- Swift 6.2+
- macOS 14+ or Linux

## Development Setup

### 1. Clone and Build

```bash
git clone https://github.com/fummicc1/swift-complexity
cd swift-complexity
swift build
```

A plain `swift build` is the default-trait build: every syntax-based metric,
no `indexstore-db`. This is what Swift Package Index and consumers run, so keep
it green. To work on LCOM4 or coupling, enable the `IndexStore` trait:

```bash
swift build --traits IndexStore
swift test --traits IndexStore
```

Switching the trait recompiles the package (it changes compile flags), so
stick to one mode per `.build` when iterating. Xcode's test action ignores
traits and only runs the default-trait suites; run the index-backed tests from
the command line.

### 2. Code Formatting

This project uses `swift-format` for consistent code style via lefthook.

#### Setup lefthook

Install lefthook:

```bash
brew install lefthook
```

Install and configure hooks:

```bash
lefthook install
```

#### Manual formatting

```bash
# Install swift-format if not already installed
brew install swift-format

# Format all Swift files
swift-format -ri Sources Tests
```

### 3. Running Tests

```bash
swift test                       # default traits (syntax-only)
swift test --traits IndexStore   # adds the LCOM4 / coupling suites
```

### 4. Building and Running

```bash
# Build
swift build

# Run with arguments
swift run SwiftComplexityCLI --help
swift run SwiftComplexityCLI Sources --verbose
```

## Code Style

- Line length: 100 characters
- Indentation: 4 spaces
- Follow the `.swift-format` configuration
- Code is automatically formatted on commit via pre-commit hooks

## Git Workflow

1. Install lefthook: `lefthook install`
2. Code changes are automatically formatted before commit via lefthook
3. Ensure all tests pass before pushing
4. Write commit messages in English and explain why the change is needed

## Tools Configuration

- **swift-format**: Code formatting (`.swift-format`)
- **lefthook**: Git hooks management (`.lefthook.yml`)
- **Swift Package Manager**: Dependency management (`Package.swift`)

## Git Hooks

This project uses lefthook for Git hooks management. The configuration in `.lefthook.yml`:

- **pre-commit**: Automatically runs `swift-format -ri Sources Tests` on Swift file changes
- **stage_fixed**: Automatically stages formatted files
- **glob filtering**: Only runs on `*.swift` files
