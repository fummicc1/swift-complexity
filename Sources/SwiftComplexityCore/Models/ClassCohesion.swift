import Foundation

/// Nominal Type kind (class/struct/actor)
public enum NominalType: String, Codable, Sendable {
    case `class`
    case `struct`
    case actor
    // Used by coupling metrics only: LCOM4 analyzes class/struct/actor and
    // never produces these cases, keeping existing cohesion output unchanged.
    case `enum`
    case `protocol`
}

/// Classification of cohesion levels
public enum CohesionLevel: String, Codable, Sendable {
    case high  // LCOM4 = 0 or 1 (ideal)
    case moderate  // LCOM4 = 2 (acceptable)
    case low  // LCOM4 >= 3 (needs refactoring)
}

/// One connected component of a type's method graph: methods that share state
/// or call one another, and the properties they use. A type with an LCOM4 of
/// N has N groups, and each one is a candidate for a type of its own.
public struct CohesionGroup: Codable, Hashable, Sendable {
    /// Methods and initializers of the group as the index names them, such as
    /// `save(id:)`, sorted by name.
    public let methods: [String]

    /// Instance properties the group's methods reach, directly or through an
    /// accessor, sorted by name.
    public let properties: [String]

    public init(methods: [String], properties: [String]) {
        self.methods = methods
        self.properties = properties
    }
}

/// Cohesion information for class/struct/actor
public struct ClassCohesion: Codable, Hashable, Sendable {
    /// Class/struct/actor name
    public let name: String

    /// Nominal Type kind
    public let type: NominalType

    /// LCOM4 value (number of connected components)
    public let lcom4: Int

    /// Method count
    public let methodCount: Int

    /// Property count
    public let propertyCount: Int

    /// Source code location
    public let location: SourceLocation

    /// Type-level metrics excluded from cohesion judgments by a
    /// `// swift-complexity:disable` comment directly above this type
    /// declaration. `nil` when nothing is suppressed; the LCOM4 value is
    /// still reported even when suppressed, only the judgment is skipped.
    public let suppressedMetrics: Set<SuppressedMetric>?

    /// The groups counted by `lcom4`, largest first. `nil` unless the
    /// analyzer records contributions and `lcom4` is 2 or more: one group
    /// leaves nothing to split.
    public let groups: [CohesionGroup]?

    /// Cohesion level (computed property)
    public var cohesionLevel: CohesionLevel {
        switch lcom4 {
        case 0, 1:
            return .high
        case 2:
            return .moderate
        default:
            return .low
        }
    }

    public init(
        name: String,
        type: NominalType,
        lcom4: Int,
        methodCount: Int,
        propertyCount: Int,
        location: SourceLocation,
        suppressedMetrics: Set<SuppressedMetric>? = nil,
        groups: [CohesionGroup]? = nil
    ) {
        self.name = name
        self.type = type
        self.lcom4 = lcom4
        self.methodCount = methodCount
        self.propertyCount = propertyCount
        self.location = location
        self.suppressedMetrics = suppressedMetrics
        self.groups = groups
    }

    /// Whether `metric` is suppressed for this type.
    public func isSuppressed(_ metric: SuppressedMetric) -> Bool {
        suppressedMetrics?.contains(metric) ?? false
    }
}

extension ClassCohesion: CustomStringConvertible {
    public var description: String {
        "\(name) (\(type.rawValue)): LCOM4=\(lcom4), cohesion=\(cohesionLevel.rawValue)"
    }
}

/// Cohesion summary for the entire file
public struct CohesionSummary: Codable, Sendable {
    /// Total number of analyzed classes/structs/actors
    public let totalClasses: Int

    /// Average LCOM4 value
    public let averageLCOM4: Double

    /// Maximum LCOM4 value
    public let maxLCOM4: Int

    /// Number of classes with low cohesion (LCOM4 >= 3)
    public let classesWithLowCohesion: Int

    public init(classes: [ClassCohesion]) {
        self.totalClasses = classes.count

        if classes.isEmpty {
            self.averageLCOM4 = 0.0
            self.maxLCOM4 = 0
            self.classesWithLowCohesion = 0
        } else {
            let lcom4Values = classes.map(\.lcom4)
            self.averageLCOM4 = Double(lcom4Values.reduce(0, +)) / Double(classes.count)
            self.maxLCOM4 = lcom4Values.max() ?? 0
            self.classesWithLowCohesion = classes.filter { $0.cohesionLevel == .low }.count
        }
    }
}

extension CohesionSummary: CustomStringConvertible {
    public var description: String {
        """
        Cohesion Summary:
          Total classes: \(totalClasses)
          Average LCOM4: \(String(format: "%.2f", averageLCOM4))
          Max LCOM4: \(maxLCOM4)
          Low cohesion classes: \(classesWithLowCohesion)
        """
    }
}
