// LCOM4 fixture for SemanticLCOMOverloadTests. Overloads share a name in the
// index (`f(_:)`), so each must stay a separate method in the graph.

// Expected LCOM4: 2. {f(Int)} via `x`, {f(String)} via `y`.
// Merged by name, the two become one method and give 1.
struct OverloadedMethods {
    var x = 0
    var y = 0
    func f(_ value: Int) { _ = x }
    func f(_ value: String) { _ = y }
}

// Expected LCOM4: 2. {init(Int)} via `x`, {init(String)} via `y`.
// Merged by name, the two become one method and give 1.
struct OverloadedInitializers {
    var x = 0
    var y = 0
    init(_ value: Int) { x = value }
    init(_ value: String) { y = value.count }
}

// Expected LCOM4: 1. `run()` calls `step(Int)`, which shares `x` with `step(String)`.
// A call must still link to the overload it resolves to.
struct OverloadCalledByMethod {
    var x = 0
    func step(_ value: Int) { _ = x }
    func step(_ value: String) { _ = x }
    func run() { step(1) }
}
