// LCOM4 fixture for SemanticLCOMExtensionTests, indexed with
// lcom4_extension_cross_file.swift. Explicit inits: an implicit one
// counts as an extra isolated method.
// methodCount: instance methods and inits from the body and every extension.
// propertyCount: stored properties only (extensions cannot add any).

struct API {}

// Expected LCOM4: 1. `a`, `b` reach `api` via `helper` (other file).
// Expected methodCount: 4 (init, a, b, helper). propertyCount: 1.
struct Gateway {
    let api: API
    init(api: API) { self.api = api }
    func a() { helper() }
    func b() { helper() }
}

// Expected LCOM4: 1. Same, extension in this file.
// Expected methodCount: 4. propertyCount: 1.
struct SameFileGateway {
    let api: API
    init(api: API) { self.api = api }
    func a() { helper() }
    func b() { helper() }
}

extension SameFileGateway {
    func helper() { _ = api }
}

// Expected LCOM4: 3. {init}, {x}, {a, b} (two extensions share `api`).
// Without extension members: 2.
// Expected methodCount: 4 (init, x, a, b); `make` is static and `isReady`
// is computed, so neither counts. propertyCount: 2.
final class ExtensionOnly {
    var api: API? = nil
    var other: API? = nil
    init() {}
    func x() { _ = other }
}

extension ExtensionOnly {
    func a() { _ = api }
}

extension ExtensionOnly {
    func b() { _ = api }
    static func make() -> ExtensionOnly { ExtensionOnly() }
    var isReady: Bool { api != nil }
}
