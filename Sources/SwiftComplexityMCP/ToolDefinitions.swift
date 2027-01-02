import MCP
import SwiftComplexityCore

/// Defines all MCP tools exposed by the swift-complexity server.
enum ToolDefinitions {
    static let allTools: [Tool] = [
        analyzeComplexity,
        analyzeCodeString,
    ]

    static let analyzeComplexity = Tool(
        name: "analyze_complexity",
        description:
            "Analyze Swift files or directories for cyclomatic complexity, cognitive complexity, and LCOM4 class cohesion metrics",
        inputSchema: .object([
            "type": .string("object"),
            "required": .array([.string("paths")]),
            "properties": .object([
                "paths": .object([
                    "type": .string("array"),
                    "items": .object(["type": .string("string")]),
                    "description": .string("Swift file paths or directory paths to analyze"),
                ]),
                "recursive": .object([
                    "type": .string("boolean"),
                    "default": .bool(false),
                    "description": .string("Recursively analyze directories"),
                ]),
                "exclude": .object([
                    "type": .string("array"),
                    "items": .object(["type": .string("string")]),
                    "default": .array([]),
                    "description": .string("Exclude file patterns (regex format)"),
                ]),
                "threshold": .object([
                    "type": .string("integer"),
                    "description": .string(
                        "Complexity threshold — only return functions at or above this value. Used as the fallback for types that match no rule in config_path."
                    ),
                ]),
                "config_path": .object([
                    "type": .string("string"),
                    "description": .string(
                        "Path to a per-type threshold config file (YAML, e.g. .swift-complexity.yml). Resolves a per-function threshold from the enclosing type name; the strictest matching rule wins."
                    ),
                ]),
                "format": .object([
                    "type": .string("string"),
                    "enum": .array([.string("text"), .string("json")]),
                    "default": .string("json"),
                    "description": .string("Output format (json recommended for programmatic use)"),
                ]),
                "cyclomatic_only": .object([
                    "type": .string("boolean"),
                    "default": .bool(false),
                    "description": .string("Report and gate on cyclomatic complexity only"),
                ]),
                "cognitive_only": .object([
                    "type": .string("boolean"),
                    "default": .bool(false),
                    "description": .string("Report and gate on cognitive complexity only"),
                ]),
                "explain": .object([
                    "type": .string("boolean"),
                    "default": .bool(false),
                    "description": .string(
                        "Add a 'contributions' list to each function: the line, construct and points behind its cyclomatic and cognitive values. With lcom4, also add 'groups' to each type whose LCOM4 is 2 or more: the methods of each group and the properties they use"
                    ),
                ]),
                "lcom4": .object([
                    "type": .string("boolean"),
                    "default": .bool(false),
                    "description": .string("Include LCOM4 class cohesion metrics"),
                ]),
                "index_store_path": .object([
                    "type": .string("string"),
                    "description": .string(
                        "IndexStore path for LCOM4 analysis (required when lcom4 is true; needs a release binary or a build with --traits IndexStore). 'swift build' writes it to \(IndexStoreGuidance.locations)"
                    ),
                ]),
                "toolchain_path": .object([
                    "type": .string("string"),
                    "description": .string("Swift toolchain path for LCOM4 (required on Linux)"),
                ]),
            ]),
        ])
    )

    static let analyzeCodeString = Tool(
        name: "analyze_code_string",
        description:
            "Analyze a Swift code string directly for complexity metrics without requiring a file on disk",
        inputSchema: .object([
            "type": .string("object"),
            "required": .array([.string("code")]),
            "properties": .object([
                "code": .object([
                    "type": .string("string"),
                    "description": .string("Swift source code to analyze"),
                ]),
                "file_name": .object([
                    "type": .string("string"),
                    "default": .string("<stdin>"),
                    "description": .string("Virtual file name for the analysis result"),
                ]),
                "explain": .object([
                    "type": .string("boolean"),
                    "default": .bool(false),
                    "description": .string(
                        "Add a 'contributions' list to each function: the line, construct and points behind its cyclomatic and cognitive values"
                    ),
                ]),
            ]),
        ])
    )
}
