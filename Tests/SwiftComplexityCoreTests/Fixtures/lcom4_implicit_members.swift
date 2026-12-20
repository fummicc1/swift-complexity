// LCOM4 fixture for SemanticLCOMImplicitMemberTests. The compiler and macros
// add members that are in the index but not in the source; LCOM4 ignores
// the methods among them.

import Observation

// Expected LCOM4: 1. {a, b} via `x`.
// The implicit `init()` and `init(x:)` are ignored; counted, they give 3.
struct MemberwiseOnly {
    var x = 0
    func a() { _ = x }
    func b() { _ = x }
}

// Expected LCOM4: 1. {increment, reset} via `count`.
// `@Observable` adds `access`, `withMutation` and `shouldNotifyObservers`,
// and the compiler adds `init()`; all ignored.
@available(macOS 14.0, *)
@Observable
final class ObservableCounter {
    var count = 0
    func increment() { count += 1 }
    func reset() { count = 0 }
}

// Expected LCOM4: 2. {init, a} via `x`, {b} via `y`.
// An initializer written in source still counts.
struct ExplicitInit {
    var x = 0
    var y = 0
    init(x: Int) { self.x = x }
    func a() { _ = x }
    func b() { _ = y }
}
