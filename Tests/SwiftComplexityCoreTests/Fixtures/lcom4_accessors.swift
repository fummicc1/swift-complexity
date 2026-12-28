// LCOM4 fixture for SemanticLCOMAccessorTests. The bodies of written accessors
// (`get`, `set`, `willSet`, `didSet`), of `lazy` initializers and of subscripts
// link methods like a method body does, but are not counted as groups.

import Observation

// MARK: - Accessors that connect methods

// Expected LCOM4: 1. `a` reads `doubled`, whose getter reads `x`, which `b` reads.
// Without following the getter: 2.
struct GetterReadsStored {
    var x = 0
    var doubled: Int { x * 2 }
    func a() -> Int { doubled }
    func b() -> Int { x }
}

// Expected LCOM4: 1. `a` assigns `x`; its `didSet` calls `refresh` and its
// `willSet` calls `log`. Without following the observers: 3.
final class ObserversCallMethods {
    var x = 0 {
        willSet { log() }
        didSet { refresh() }
    }
    var y = 0
    func refresh() { _ = y }
    func log() {}
    func a() { x = 1 }
}

// Expected LCOM4: 1. `a` reads `cache`, whose initializer reads `seed`, which `b` reads.
// The index puts that reference in the property itself, not in an accessor.
final class LazyInitializer {
    var seed = 0
    lazy var cache: Int = { seed * 2 }()
    func a() -> Int { cache }
    func b() -> Int { seed }
}

// Expected LCOM4: 1. `a` -> `two` -> `one` -> `x`, and `b` -> `viaMethod` -> `helper()` -> `x`.
// Without following the getters: 3.
struct ComputedChain {
    var x = 0
    var one: Int { x + 1 }
    var two: Int { one + 1 }
    var viaMethod: Int { helper() }
    func helper() -> Int { x }
    func a() -> Int { two }
    func b() -> Int { viaMethod }
}

// Expected LCOM4: 1. `a` uses the subscript, whose getter reads `items`, which `b` reads.
struct SubscriptGetter {
    var items: [Int] = []
    var count = 0
    subscript(i: Int) -> Int { items[i] }
    func a() -> Int { self[0] }
    func b() -> Int { items.count }
}

// Expected LCOM4: 1. Same as `GetterReadsStored`, with the computed property in an extension.
struct ComputedInExtension {
    var x = 0
    func a() -> Int { doubled }
    func b() -> Int { x }
}
extension ComputedInExtension {
    var doubled: Int { x * 2 }
}

// Expected LCOM4: 1. `a` reads `label`, whose getter reads `count`, which `b` changes.
// The accessors `@Observable` generates for `count` are not followed.
@available(macOS 14.0, *)
@Observable
final class ObservableComputed {
    var count = 0
    var label: String { "\(count)" }
    func a() -> String { label }
    func b() { count += 1 }
}

// Expected LCOM4: 1. No method uses `summary`, but its getter reads `x` (used by `a`)
// and `y` (used by `b`). Following only the accessors a method uses would give 2.
struct UnusedComputedJoins {
    var x = 0
    var y = 0
    var summary: Int { x + y }
    func a() -> Int { x }
    func b() -> Int { y }
}

// Expected LCOM4: 1. The shape of a SwiftUI view: only `body` reads the state of
// both methods. Following only the accessors a method uses would give 2.
struct ViewLikeBody {
    var name = ""
    var isLoading = false
    var body: String { isLoading ? "…" : name }
    func validate() -> Bool { !name.isEmpty }
    func reload() -> Bool { isLoading }
}

// Expected LCOM4: 1. No method uses `proxy`, but its setter assigns `x` (used by `a`)
// and `y` (used by `b`). Following only the accessors a method uses would give 2.
final class SetterJoins {
    var x = 0
    var y = 0
    var proxy: Int {
        get { 0 }
        set {
            x = newValue
            y = newValue
        }
    }
    func a() -> Int { x }
    func b() -> Int { y }
}

// MARK: - Accessors that leave the value as it was

// Expected LCOM4: 1. `a` and `b` use the same computed property, so they were
// already linked before accessors were followed.
struct GetSetShared {
    var x = 0
    var y = 0
    var both: Int {
        get { x }
        set { y = newValue }
    }
    mutating func a() { both = 1 }
    func b() -> Int { both }
}

// Expected LCOM4: 1. `a` and `b` share `x`. The getter of `title` touches no
// state; counted as a group of its own, it would give 2.
struct ConstantComputed {
    var x = 0
    var title: String { "t" }
    func a() -> Int { x }
    func b() -> Int { x + 1 }
}

// Expected LCOM4: 2. {a} via `px` -> `x`, {b} via `py` -> `y`. Getters that read
// separate state must not be linked to each other.
struct SeparateComputed {
    var x = 0
    var y = 0
    var px: Int { x }
    var py: Int { y }
    func a() -> Int { px }
    func b() -> Int { py }
}

// Expected LCOM4: 2. {a} via `x`, {b} via `y`. No accessor is written, and the
// ones the compiler adds to stored properties must not link anything.
struct StoredOnly {
    var x = 0
    var y = 0
    func a() -> Int { x }
    func b() -> Int { y }
}

// Expected LCOM4: 2. {a} via `x`, {helper} via `y`. No method uses `v`; its getter
// calls `helper`, which links the getter to `helper` only.
struct UnusedComputedCallsMethod {
    var x = 0
    var y = 0
    var v: Int { helper() }
    func helper() -> Int { y }
    func a() -> Int { x }
}

// Expected LCOM4: 2. {a} uses only a static computed property, {b} via `x`.
// Static members are not part of the graph.
struct StaticComputed {
    var x = 0
    static var shared: Int { 1 }
    func a() -> Int { Self.shared }
    func b() -> Int { x }
}

// Expected LCOM4: 0. No methods: an accessor alone is not a group.
struct BodyOnly {
    var name = ""
    var isLoading = false
    var body: String { isLoading ? "…" : name }
}

// Expected LCOM4: 1. One method.
struct OneMethodWithComputed {
    var x = 0
    var doubled: Int { x * 2 }
    func a() -> Int { doubled }
}

// MARK: - Subscript overloads

// Expected LCOM4: 2. {a} via `subscript(Int)` -> `xs`, {b} via `subscript(String)` -> `ys`.
// Both subscripts are named `subscript(_:)`; matched by name, they become one
// property and give 1.
struct SubscriptOverloads {
    var xs: [Int] = []
    var ys: [String: Int] = [:]
    subscript(_ i: Int) -> Int { xs[i] }
    subscript(_ k: String) -> Int { ys[k] ?? 0 }
    func a() -> Int { self[0] }
    func b() -> Int { self["k"] }
}
