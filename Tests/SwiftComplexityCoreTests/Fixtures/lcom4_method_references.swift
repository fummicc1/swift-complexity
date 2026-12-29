// LCOM4 fixture for SemanticLCOMMethodReferenceTests. A method used as a value
// (`map(helper)`) is linked like a called one, although the index records no call.

// MARK: - Methods that are used

// Expected LCOM4: 1. `run` passes `helper` to `map`. Following calls only: 2.
struct PassedAsValue {
    var items: [Int] = []
    func run() -> [Int] { items.map(helper) }
    func helper(_ value: Int) -> Int { value + 1 }
}

// Expected LCOM4: 1. As above, written with `self.`.
struct PassedAsValueThroughSelf {
    var items: [Int] = []
    func run() -> [Int] { items.map(self.helper) }
    func helper(_ value: Int) -> Int { value + 1 }
}

// Expected LCOM4: 1. The getter of `mapped` passes `helper`, and `run` reads `mapped`.
struct PassedAsValueInAccessor {
    var items: [Int] = []
    var mapped: [Int] { items.map(helper) }
    func run() -> [Int] { mapped }
    func helper(_ value: Int) -> Int { value + 1 }
}

// Expected LCOM4: 1. `run` calls `helper` directly.
struct CalledDirectly {
    var x = 0
    func run() -> Int { helper(x) }
    func helper(_ value: Int) -> Int { value + 1 }
}

// Expected LCOM4: 1. `run` calls `helper` in a closure.
struct CalledInClosure {
    var items: [Int] = []
    func run() -> [Int] { items.map { helper($0) } }
    func helper(_ value: Int) -> Int { value + 1 }
}

// MARK: - Methods that stay apart

// Expected LCOM4: 2. {run} via `items`, {helper}: no method uses `helper`.
struct NeverUsed {
    var items: [Int] = []
    func run() -> [Int] { items.map { $0 + 1 } }
    func helper(_ value: Int) -> Int { value + 1 }
}

// Expected LCOM4: 2. {run} via `items`, {helper}: `run` passes a local closure
// that only shares the method's name.
struct ShadowedByLocal {
    var items: [Int] = []
    func run() -> [Int] {
        let helper: (Int) -> Int = { $0 + 1 }
        return items.map(helper)
    }
    func helper(_ value: Int) -> Int { value + 1 }
}

// Expected LCOM4: 2. {run, helper(Int)} via `items`, {helper(String)}: only the
// overload that `map` resolves to is linked.
struct OverloadPassedAsValue {
    var items: [Int] = []
    func run() -> [Int] { items.map(helper) }
    func helper(_ value: Int) -> Int { value + 1 }
    func helper(_ value: String) -> Int { value.count }
}
