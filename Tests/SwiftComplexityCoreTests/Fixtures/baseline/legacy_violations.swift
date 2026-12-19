// Fixture for the baseline comparison tests. Each branch is a flat `if`, so
// cyclomatic = number of ifs + 1 and cognitive = number of ifs.
//
// Expected values (cyclomatic / cognitive):
//   LegacyParser.parse   18 / 17
//   LegacyLayout.layout  20 / 19
//   render               16 / 15
//   small                 3 /  2
//   tiny                  1 /  0

struct LegacyParser {
    func parse(_ input: Int) -> Int {
        var total = 0
        if input > 1 { total += 1 }
        if input > 2 { total += 2 }
        if input > 3 { total += 3 }
        if input > 4 { total += 4 }
        if input > 5 { total += 5 }
        if input > 6 { total += 6 }
        if input > 7 { total += 7 }
        if input > 8 { total += 8 }
        if input > 9 { total += 9 }
        if input > 10 { total += 10 }
        if input > 11 { total += 11 }
        if input > 12 { total += 12 }
        if input > 13 { total += 13 }
        if input > 14 { total += 14 }
        if input > 15 { total += 15 }
        if input > 16 { total += 16 }
        if input > 17 { total += 17 }
        return total
    }
}

final class LegacyLayout {
    func layout(_ width: Int) -> Int {
        var total = 0
        if width > 1 { total += 1 }
        if width > 2 { total += 2 }
        if width > 3 { total += 3 }
        if width > 4 { total += 4 }
        if width > 5 { total += 5 }
        if width > 6 { total += 6 }
        if width > 7 { total += 7 }
        if width > 8 { total += 8 }
        if width > 9 { total += 9 }
        if width > 10 { total += 10 }
        if width > 11 { total += 11 }
        if width > 12 { total += 12 }
        if width > 13 { total += 13 }
        if width > 14 { total += 14 }
        if width > 15 { total += 15 }
        if width > 16 { total += 16 }
        if width > 17 { total += 17 }
        if width > 18 { total += 18 }
        if width > 19 { total += 19 }
        return total
    }
}

func render(_ value: Int) -> Int {
    var total = 0
    if value > 1 { total += 1 }
    if value > 2 { total += 2 }
    if value > 3 { total += 3 }
    if value > 4 { total += 4 }
    if value > 5 { total += 5 }
    if value > 6 { total += 6 }
    if value > 7 { total += 7 }
    if value > 8 { total += 8 }
    if value > 9 { total += 9 }
    if value > 10 { total += 10 }
    if value > 11 { total += 11 }
    if value > 12 { total += 12 }
    if value > 13 { total += 13 }
    if value > 14 { total += 14 }
    if value > 15 { total += 15 }
    return total
}

func small(_ value: Int) -> Int {
    var total = 0
    if value > 1 { total += 1 }
    if value > 2 { total += 2 }
    return total
}

func tiny() -> Int {
    1
}
