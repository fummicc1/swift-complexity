import SwiftUI
import Testing

@testable import Sample

@Test func clampedAndCounter() {
    let counter = Counter()
    counter.bump(by: 20)
    #expect(counter.level == 10)
    counter.bump()
    counter.reset()
    #expect(counter.resets == 1)
    #expect(counter.classify(5, low: 1, high: 3) == "above:no")
}

@Test func grid() {
    var grid = Grid(width: 2, height: 2)
    grid[1, 1] = 4
    #expect(grid[1, 1] == 4)
    #expect(grid[3] == 4)
    #expect(grid.total == 4)
}

@Test func shapes() {
    #expect(Shape.circle(1).describe() == "circle")
    #expect(Shape.square(2).area == 4)
    #expect(topLevel([1, 2, 4]) == 6)
}

@MainActor @Test func views() {
    let model = ViewModel()
    model.add("a")
    model.query = "a"
    #expect(model.filtered == ["a"])
    _ = Badge(count: 100).body
}
