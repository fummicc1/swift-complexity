# LCOM4 Class Cohesion

LCOM4 (Lack of Cohesion of Methods) counts the groups of methods in a type
that have nothing to do with each other. Two methods belong to the same group
when they use the same property or when one calls the other or passes it as a
value, as in `items.map(helper)`. An LCOM4 of 1 means every method is connected
to the rest; an LCOM4 of 2 or more means the type holds that many separate
responsibilities and could be split along them.

## Usage

LCOM4 reads the index store that a build produces, so build the project first:

```bash
swift build
swift-complexity Sources --lcom4 --index-store-path .build/debug/index/store
```

With Swift 6.4 or later, pass `.build/out` instead: see
[Index store location](usage.md#index-store-location).

On Linux, `--toolchain-path` is also required. The binary must carry the
`IndexStore` trait: Homebrew, GitHub Releases, and the GitHub Action ship it;
a source build needs `swift build --traits IndexStore`
(see [Installation](installation.md#build-from-source)).

## What Counts

- **Methods**: Instance methods and initializers. Static methods and static
  properties are not counted.
- **Extensions**: Methods declared in extensions of the type, in any file and
  any module of the index, count as its methods. An extension in a file that
  `--exclude` matches does not count, even when it is not among the analyzed
  paths: the index also holds code you did not analyze, such as test helpers
  whenever tests were built (e.g. `--exclude '/Tests/'`).
- **Generated members**: Methods that the compiler or a macro generates (a
  memberwise initializer, the methods `@Observable` adds) are not counted.
- **Accessors**: The accessors written on a property (`get`, `set`, `willSet`,
  `didSet`), `lazy` initializers and subscripts link the methods that share
  state through them, but are not counted as groups. A computed property that
  no method uses still links the methods whose properties it reads.

## How References Are Resolved

Property accesses and method references are resolved through IndexStoreDB, so
both `self.property` and `property` are detected. A type that is missing from
the index falls back to a syntax-only estimate, which reads method bodies only
and links a method only where it is called, not where it is passed as a value.

## Reporting

Every format shows the LCOM4 values. The `xcode` and `sarif` formats flag an
LCOM4 of 3 or more as a warning and 5 or more as an error. LCOM4 does not
change the exit code.

To exempt a reviewed type, put `// swift-complexity:disable lcom4` above its
declaration (see
[Suppressing Specific Violations](usage.md#suppressing-specific-violations)).
