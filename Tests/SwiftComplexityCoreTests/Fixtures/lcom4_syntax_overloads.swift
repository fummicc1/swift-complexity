// LCOM4 fixture for SemanticLCOMSyntaxOverloadTests. Never indexed: every
// type uses the syntax fallback.

// Expected LCOM4: 2. {load(Int)} via `p`, {load(String)} via `q`. Merged: 1.
struct TypeOverloads {
    var p = 0
    var q = 0
    func load(_ value: Int) { _ = p }
    func load(_ value: String) { _ = q }
}

// Expected LCOM4: 2. {save(id:)} via `p`, {save(name:)} via `q`. Merged: 1.
struct LabelOverloads {
    var p = 0
    var q = 0
    func save(id: Int) { _ = p }
    func save(name: String) { _ = q }
}

// Expected LCOM4: 2. {init(x:)} via `x`, {init(y:)} via `y`. Merged: 1.
struct SeveralInitializers {
    var x = 0
    var y = 0
    init(x: Int) { self.x = x }
    init(y: Int) { self.y = y }
}

// Expected LCOM4: 2. {run, save(id:)}, {save(name:)}. Labels pick `save(id:)`.
struct CallPicksOverloadByLabels {
    var p = 0
    var q = 0
    func save(id: Int) { _ = p }
    func save(name: String) { _ = q }
    func run() { save(id: 1) }
}

// Expected LCOM4: 1. `step(1)` links to both overloads: syntax has no types.
// The index path gives 2.
struct CallToTypeOverloads {
    var p = 0
    var q = 0
    func step(_ value: Int) { _ = p }
    func step(_ value: String) { _ = q }
    func run() { step(1) }
}

// Expected LCOM4: 1. The trailing closure fills `completion`, which the call does not label.
struct CallWithTrailingClosure {
    var p = 0
    func notify(_ value: Int, completion: () -> Void) { _ = p }
    func run() { notify(1) {} }
}

// Expected LCOM4: 1. `f(1) {}` is `f(_:done:)`, and `run` shares `p` with `f(_:)`.
// Matched on the written labels alone, the call picks `f(_:)` and gives 2.
struct TrailingClosureOverloads {
    var p = 0
    var q = 0
    func f(_ value: Int) { _ = p }
    func f(_ value: Int, done: () -> Void) { _ = q }
    func run() {
        _ = p
        f(1) {}
    }
}

// Expected LCOM4: 1. The call has two trailing closures, so it is
// `f(_:done:failed:)`, and `run` shares `p` with `f(_:done:)`.
// Picking `f(_:done:)` instead gives 2.
struct SeveralTrailingClosures {
    var p = 0
    var q = 0
    func f(_ value: Int, done: () -> Void) { _ = p }
    func f(_ value: Int, done: () -> Void, failed: () -> Void) { _ = q }
    func run() {
        _ = p
        f(1) {
        } failed: {
        }
    }
}

// Expected LCOM4: 1. The call leaves out `retries`, so no labels match; links by name.
struct CallWithDefaultArgument {
    var p = 0
    func notify(_ value: Int, retries: Int = 3) { _ = p }
    func run() { notify(1) }
}
