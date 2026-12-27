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

// Expected LCOM4: 1. Trailing closure breaks the label match; links by name.
struct CallWithTrailingClosure {
    var p = 0
    func notify(_ value: Int, completion: () -> Void) { _ = p }
    func run() { notify(1) {} }
}
