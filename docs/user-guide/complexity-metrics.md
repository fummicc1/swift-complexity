# Complexity Metrics

This document provides detailed explanations of the complexity metrics supported by swift-complexity.

## Cyclomatic Complexity

Cyclomatic complexity measures the number of linearly independent paths through a program's source code. It quantifies the complexity of a program by counting the number of decision points.

### Calculation Method

The cyclomatic complexity is the number of decision points plus 1. The 1 is the
base complexity, for the entry point.

### Decision Points

The following Swift language constructs contribute to cyclomatic complexity:

#### Conditional Statements

- `if` statements: +1 for each condition (`if let a, b` has two conditions: +2)
- `guard` statements: +1 for each condition
- `else if` clauses: +1 for each condition
- Ternary operators (`? :`): +1

#### Loop Statements

- `while` loops: +1 for each condition
- `for` loops: +1, plus +1 for a `where` clause
- `repeat-while` loops: +1

#### Switch Statements

- Each `case` label: +1 (a label with several patterns, such as `case 1, 2:`, counts once)
- The `switch` itself and `default`: not counted

#### Logical Operators

- `&&` (logical AND): +1 for each occurrence
- `||` (logical OR): +1 for each occurrence
- `??` (nil-coalescing): +1 for each occurrence

#### Exception Handling

- `catch` blocks: +1 for each `catch`

#### Conditional Compilation

- `#if` / `#elseif` / `#else`: only one clause is compiled, so only the most complex clause counts

### Example

```swift
func calculateDiscount(amount: Double, customerType: String) -> Double {
    // Base complexity: 1
    
    if amount > 1000 {  // +1
        if customerType == "premium" {  // +1
            return amount * 0.15
        } else if customerType == "gold" {  // +1
            return amount * 0.10
        } else {
            return amount * 0.05
        }
    } else if amount > 500 {  // +1
        return amount * 0.03
    }
    
    return 0
}
// Total cyclomatic complexity: 5
```

## Cognitive Complexity

Cognitive complexity measures how difficult the code is for humans to understand. Unlike cyclomatic complexity, it takes into account the nesting level of control structures, as nested code is harder to understand.

### Calculation Method

Cognitive complexity is calculated by assigning points for:

1. Control flow structures
2. Nesting increments
3. Logical operator sequences

### Scoring Rules

#### Basic Control Structures (+1 each)

- `if`, `else if`, `else`
- `switch` (once for the whole statement; `case` labels add nothing)
- `for`, `while`, `repeat-while`
- `guard`
- `catch`
- Ternary operators (`? :`)

#### Nesting Increment

The body of each of these structures is one nesting level deeper:

- `if` and `else if`
- `switch`
- `for`, `while`, `repeat-while`
- `catch`

The nesting level is added to the base score of nested `if`, `switch`, loop, `catch` and ternary structures. `else if` and `else` never receive it, and `guard` adds +1 without a nesting increment.

The block of a plain `else` and the body of a closure are not a deeper level: a structure inside them is scored at the level of the surrounding code.

#### Conditional Compilation

- `#if` / `#elseif` / `#else`: only the most complex clause counts; the directive adds no nesting

#### Logical Operator Sequences

- First `&&` or `||` in a sequence: +0
- Each additional `&&` or `||` in the same sequence: +1
- Any other binary operator between them (`>`, `==`, `+`, ...) starts a new sequence
- Operators in the condition of an `if` or `else if` are not counted

### Nesting Examples

```swift
func processData(items: [String]) {
    for item in items {  // +1 (base)
        if item.isEmpty {  // +1 (base) + 1 (nesting) = +2
            continue
        }
        
        if item.count > 10 {  // +1 (base) + 1 (nesting) = +2
            for char in item {  // +1 (base) + 2 (nesting) = +3
                if char.isNumber {  // +1 (base) + 3 (nesting) = +4
                    // Process number
                }
            }
        }
    }
}
// Total cognitive complexity: 12
```

### Logical Operators Examples

```swift
func isEligible(isMember: Bool, hasCoupon: Bool, isStaff: Bool) -> Bool {
    return isMember && hasCoupon && isStaff  // +0 (first &&) + 1 (second &&)
}
// Total cognitive complexity: 1

func isInRange(x: Int, y: Int, z: Int) -> Bool {
    return x > 1 && y > 2 && z > 3  // each `>` starts a new sequence: +0
}
// Total cognitive complexity: 0

func validateUser(name: String, age: Int, email: String) -> Bool {
    if !name.isEmpty && age >= 18 && email.contains("@") {  // +1 (if); the condition's operators are not counted
        return true
    }
    return false
}
// Total cognitive complexity: 1
```

### Differences from SonarSource's Definition

swift-complexity takes its scoring structure from the SonarSource white paper,
but it scores the following cases differently (measured with 1.7.0):

- The white paper adds +1 for each sequence of like logical operators. Here the
  first operator of a sequence is free and each further one adds +1, so
  `a && b` scores 0.
- A comparison or arithmetic operator between two logical operators starts a
  new sequence, so `x > 1 && y > 2 && z > 3` scores 0.
- Logical operators in the condition of an `if` or `else if` are not counted.
- The white paper nests the block of an `else` and the body of a closure one
  level deeper. Here they stay at the level of the surrounding code.

Scores are therefore not comparable with SonarQube's for the same code.

## Comparison

| Aspect | Cyclomatic Complexity | Cognitive Complexity |
|--------|----------------------|---------------------|
| **Purpose** | Measure testing complexity | Measure readability |
| **Nesting** | Not considered | Heavily weighted |
| **Logical Operators** | Each operator +1 | Sequences weighted |
| **Best for** | Test case planning | Code review |

## Interpretation Guidelines

These bands are rules of thumb for reading the numbers, not part of either
metric's definition. The cyclomatic bands are the commonly cited ones that
start from McCabe's limit of 10. The cognitive bands have no published source;
they are this project's own suggestion. Pick a threshold from your own code
base rather than from these tables.

### Cyclomatic Complexity Thresholds

- **1-10**: Simple, easy to test
- **11-20**: Moderate complexity, acceptable
- **21-50**: Complex, should be simplified
- **50+**: Very complex, refactor immediately

### Cognitive Complexity Thresholds

- **1-5**: Very readable
- **6-10**: Readable
- **11-15**: Moderate difficulty
- **16-25**: Hard to understand
- **25+**: Very hard to understand, refactor

## Implementation Notes

### Swift-Specific Considerations

#### Optional Chaining and Nil-Coalescing

Optional chaining (`?.`) is not counted as it doesn't add control flow complexity.

Nil-coalescing (`a ?? b`) is a branch, so it adds +1 to cyclomatic complexity. Following SonarSource's specification, it adds nothing to cognitive complexity.

#### Closures and Nested Declarations

Closures count toward the function that contains them.

Nested functions, methods of local types, and local computed properties are reported as functions of their own, so their bodies are not added to the enclosing function.

#### Error Handling

- `try?` and `try!`: Not counted
- `do-catch` blocks: each `catch` is counted; `do` is not
- `throws` and calls marked `try`: Not counted

### Limitations

1. **Per function only**: A function that is simple by itself but calls many others scores low. Calls are not followed
2. **Syntax only**: Both metrics count control-flow syntax. They say nothing about algorithmic cost, naming, or how hard the domain logic is
3. **Stored property initializers**: A closure that initializes a stored property (including `lazy var`) is not reported ([#68](https://github.com/fummicc1/swift-complexity/issues/68))

## References

- [Cyclomatic Complexity - McCabe (1976)](https://www.literateprogramming.com/mccabe.pdf)
- [Cognitive Complexity - SonarSource](https://www.sonarsource.com/docs/CognitiveComplexity.pdf)
- [Swift Language Reference](https://docs.swift.org/swift-book/)
