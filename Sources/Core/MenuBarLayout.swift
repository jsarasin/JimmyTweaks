import Foundation

struct MenuBarEntry {
    let id: String
    let title: String
    let destination: SearchDestination
}

struct MenuBarLayout: Codable, Equatable {
    var order: [String] = []
    var hidden: Set<String> = []
    var deleted: Set<String> = []

    func ordered<T>(_ entries: [T], id: (T) -> String) -> [T] {
        let positions = Dictionary(order.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: min)
        return entries.enumerated().sorted {
            let a = positions[id($0.element)] ?? (order.count + $0.offset)
            let b = positions[id($1.element)] ?? (order.count + $1.offset)
            return a < b
        }.map(\.element)
    }
    mutating func move(_ id: String, before next: String?, available: [String]) {
        var ids = ordered(available, id: { $0 }).filter { $0 != id }
        ids.insert(id, at: next.flatMap { ids.firstIndex(of: $0) } ?? ids.count)
        // Preserve choices for temporarily absent activities/apps.
        order = ids + order.filter { !ids.contains($0) }
    }
}

extension PreferenceStore {
    var menuBarLayout: MenuBarLayout {
        get {
            guard let data = defaults.data(forKey: "mishmash.menuBarLayout"),
                  let layout = try? JSONDecoder().decode(MenuBarLayout.self, from: data) else { return MenuBarLayout() }
            return layout
        }
        set {
            guard let data = try? JSONEncoder().encode(newValue) else { return }
            defaults.set(data, forKey: "mishmash.menuBarLayout")
            NotificationCenter.default.post(name: .preferencesChanged, object: self)
        }
    }
}
