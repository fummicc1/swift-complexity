// Module LCOM4FixtureTests: extends `Client` from another module.

@testable import LCOM4Fixture

extension Client {
    func useB() { b() }
}
