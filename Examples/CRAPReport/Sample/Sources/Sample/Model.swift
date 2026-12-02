import Foundation

@propertyWrapper
public struct Clamped {
    private var value: Int
    private let range: ClosedRange<Int>

    public init(wrappedValue: Int, _ range: ClosedRange<Int>) {
        self.range = range
        self.value = min(max(wrappedValue, range.lowerBound), range.upperBound)
    }

    public var wrappedValue: Int {
        get { value }
        set {
            if newValue < range.lowerBound {
                value = range.lowerBound
            } else if newValue > range.upperBound {
                value = range.upperBound
            } else {
                value = newValue
            }
        }
    }

    public var projectedValue: ClosedRange<Int> { range }
}

public struct Grid {
    private var cells: [Int]
    public let width: Int

    public init(
        width: Int,
        height: Int
    ) {
        self.width = width
        self.cells = Array(repeating: 0, count: width * height)
    }

    public subscript(row: Int, column: Int) -> Int {
        get {
            guard row >= 0, column >= 0, column < width else { return 0 }
            return cells[row * width + column]
        }
        set {
            guard row >= 0, column >= 0, column < width else { return }
            cells[row * width + column] = newValue
        }
    }

    public subscript(index: Int) -> Int { index < cells.count ? cells[index] : 0 }

    public static subscript(
        empty width: Int
    ) -> Grid {
        Grid(width: width, height: 0)
    }

    public var total: Int {
        cells.reduce(0) { partial, cell in
            cell > 0 ? partial + cell : partial
        }
    }
}

public final class Counter {
    @Clamped(0...10) public var level: Int = 0

    public var history: [Int] = [] {
        willSet {
            if newValue.count > 100 { print("history is long") }
        }
        didSet {
            if history.count < oldValue.count {
                resets += 1
            }
        }
    }

    public private(set) var resets = 0

    public lazy var label: String = {
        level > 5 ? "high" : "low"
    }()

    public init() {}

    deinit {
        if resets > 0 { print("reset \(resets) times") }
    }

    public func bump(by amount: Int = 1) {
        level += amount
        history.append(level)
    }

    public func reset() { history = [] }

    public func classify<T: Comparable>(
        _ value: T,
        low: T,
        high: T
    ) -> String
    where T: Sendable {
        func describe(_ flag: Bool) -> String {
            flag ? "yes" : "no"
        }
        if value < low {
            return "below:" + describe(true)
        } else if value > high {
            return "above:" + describe(false)
        }
        return "inside"
    }

    public func load(
        from url: URL
    ) async throws -> Int {
        let data = try Data(contentsOf: url)
        guard !data.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        return data.count
    }
}

public protocol Describable {
    var name: String { get }
    func describe() -> String
}

extension Describable {
    public func describe() -> String {
        name.isEmpty ? "(unnamed)" : name
    }
}

public enum Shape: Describable {
    case circle(Double)
    case square(Double)

    public var name: String {
        switch self {
        case .circle: return "circle"
        case .square: return "square"
        }
    }

    public static func + (lhs: Shape, rhs: Shape) -> Double { lhs.area + rhs.area }

    public var area: Double {
        switch self {
        case .circle(let r): return .pi * r * r
        case .square(let s): return s * s
        }
    }

    #if DEBUG
        public func debugDump() -> String { "\(name) \(area)" }
    #else
        public func releaseOnly() -> String { name }
    #endif
}

public func topLevel(_ values: [Int]) -> Int {
    var sum = 0
    for value in values where value % 2 == 0 {
        sum += value
    }
    return sum
}

public func neverCalled(_ flag: Bool) -> Int {
    if flag { return 1 }
    return 0
}
