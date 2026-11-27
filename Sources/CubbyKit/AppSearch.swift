import Foundation

/// Search in the Cubby bar: which apps match what the user typed, best first.
/// Matching ignores case and accents. A match at the start of a word ranks
/// first, then the word initials ("pd" finds Proton Drive), then anywhere in
/// the name. Equal matches keep the order they came in (the bar's order).
public enum AppSearch {
    public static func rank<T>(_ items: [T], query: String, name: (T) -> String) -> [T] {
        let needle = normalize(query).trimmingCharacters(in: .whitespaces)
        guard !needle.isEmpty else { return items }
        let scored = items.enumerated().compactMap { index, item -> (score: Int, index: Int, item: T)? in
            score(normalize(name(item)), needle).map { ($0, index, item) }
        }
        return scored.sorted { ($0.score, $0.index) < ($1.score, $1.index) }.map(\.item)
    }

    /// 0 the whole name starts with it, 1 a later word starts with it, 2 initials, 3 anywhere; nil no match.
    static func score(_ name: String, _ needle: String) -> Int? {
        if name.hasPrefix(needle) { return 0 }
        let words = name.split { !$0.isLetter && !$0.isNumber }.map(String.init)
        if words.contains(where: { $0.hasPrefix(needle) }) { return 1 }
        let initials = String(words.compactMap(\.first))
        if !needle.contains(" "), initials.hasPrefix(needle) { return 2 }
        if name.contains(needle) { return 3 }
        return nil
    }

    static func normalize(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}
