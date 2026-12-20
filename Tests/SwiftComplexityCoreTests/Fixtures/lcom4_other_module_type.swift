// Module LCOM4Fixture. Expected: LCOM4 2, 2 methods ({useA} via `a`, {useB} via `b`).
// lcom4_other_module_extension.swift excluded: LCOM4 1, 1 method.
struct Client {
    var a: () -> Void
    var b: () -> Void
}

extension Client {
    func useA() { a() }
}
