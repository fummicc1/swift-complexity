// Never indexed: this `State` must use the syntax fallback, not a same-named indexed type.

// Expected LCOM4: 4. Each method uses its own property.
struct State {
    var p: Int = 0
    var q: Int = 0
    var r: Int = 0
    var s: Int = 0
    func a() { _ = p }
    func b() { _ = q }
    func c() { _ = r }
    func d() { _ = s }
}
