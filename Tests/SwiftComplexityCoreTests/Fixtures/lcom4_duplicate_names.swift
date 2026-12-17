// LCOM4 fixture for SemanticLCOMTypeResolutionTests, indexed with
// lcom4_duplicate_names_top_level.swift. Three `State` types, each with a
// different LCOM4: resolving the wrong one gives a wrong value.

struct API {}

enum First {
    // Expected LCOM4: 2. {init}, {a, b} via `p`.
    struct State {
        var p: API? = nil
        init() {}
        func a() { _ = p }
        func b() { _ = p }
    }
}

enum Second {
    // Expected LCOM4: 3. {init}, {a, c} via `p`, {b} via `q`.
    struct State {
        var p: API? = nil
        var q: API? = nil
        init() {}
        func a() { _ = p }
        func b() { _ = q }
    }
}

extension Second.State {
    func c() { _ = p }
}
