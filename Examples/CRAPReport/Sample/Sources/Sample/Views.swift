import SwiftUI

@MainActor
public final class ViewModel: ObservableObject {
    @Published public var items: [String] = []
    @Published public var query = "" {
        didSet {
            if query.isEmpty { items = [] }
        }
    }

    public init() {}

    public var filtered: [String] {
        items.filter { query.isEmpty || $0.contains(query) }
    }

    public func add(_ item: String) {
        guard !item.isEmpty else { return }
        items.append(item)
    }
}

public struct ItemList: View {
    @StateObject private var model = ViewModel()
    @State private var draft = ""
    let title: String

    public init(title: String) { self.title = title }

    public var body: some View {
        VStack {
            Text(title)
            if model.filtered.isEmpty {
                emptyState
            } else {
                ForEach(model.filtered, id: \.self) { item in
                    row(for: item)
                }
            }
            Button("Add") {
                model.add(draft)
                draft = ""
            }
        }
    }

    private var emptyState: some View {
        Text("No items")
    }

    @ViewBuilder
    private func row(for item: String) -> some View {
        if item.count > 10 {
            Text(item).font(.caption)
        } else {
            Text(item)
        }
    }
}

public struct Badge: View {
    let count: Int
    public init(count: Int) { self.count = count }
    public var body: some View { Text(count > 99 ? "99+" : "\(count)") }
}
