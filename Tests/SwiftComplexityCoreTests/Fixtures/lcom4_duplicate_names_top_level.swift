// Top-level `State`; same name as First.State, Second.State (lcom4_duplicate_names.swift).

// Expected LCOM4: 1. `init` and `a` share `p`.
struct State {
    let p: API
    init(p: API) { self.p = p }
    func a() { _ = p }
}
