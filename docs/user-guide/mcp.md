# MCP Server and Claude Plugin

The MCP (Model Context Protocol) server exposes complexity analysis as tools
for LLM agents like Claude Code.

## Installation

```bash
# Homebrew (macOS, recommended)
brew install fummicc1/tap/swift-complexity-mcp

# Mint: MCP server only
mint install fummicc1/swift-complexity SwiftComplexityMCP

# Mint: both CLI and MCP server at once
mint install fummicc1/swift-complexity
```

## Tools

| Tool | Description |
|---|---|
| `analyze_complexity` | Analyze Swift files/directories on disk (recursive, threshold, per-type thresholds via `config_path`, LCOM4 support) |
| `analyze_code_string` | Analyze a Swift code string directly without files on disk |

## Configuration

Claude Code (`settings.json`) and Claude Desktop
(`claude_desktop_config.json`) take the same entry:

```json
{
  "mcpServers": {
    "swift-complexity": {
      "command": "SwiftComplexityMCP"
    }
  }
}
```

## Claude Plugin

A Claude Code plugin is available in `claude-plugin/`. It bundles the MCP
server configuration and an `analyze-complexity` skill that guides Claude
through complexity analysis workflows.

The plugin requires the `SwiftComplexityMCP` binary in your PATH. Install it
as described above, then load the plugin:

```bash
# Load the plugin
claude --plugin-dir ./claude-plugin

# Use the skill
/swift-complexity:analyze-complexity
```
