import Foundation

/// Loads the app author's nutrition science notes from the `Knowledge` folder.
///
/// Every `.md` or `.txt` file in `Intake/Knowledge/` ships with the app and is
/// injected into the AI prompts, so every scan and meal plan follows the dietary
/// philosophy written there — therapeutic additions like a tablespoon of a
/// specific oil, seed-only meals, and the whole-foods-only rule.
///
/// Files whose name starts with `_` are ignored (templates, notes-to-self).
nonisolated enum KnowledgeLibrary: Sendable {
    /// Safety cap so very large note collections can't blow up the prompt.
    static let characterBudget = 20_000

    private static var files: [(title: String, text: String)] {
        var found: [String: String] = [:]
        for ext in ["md", "txt"] {
            // The folder may land in the bundle either flattened or as a
            // "Knowledge" subdirectory depending on how Xcode syncs it.
            for subdirectory in ["Knowledge", nil] {
                for url in Bundle.main.urls(forResourcesWithExtension: ext, subdirectory: subdirectory) ?? [] {
                    let name = url.deletingPathExtension().lastPathComponent
                    guard !name.hasPrefix("_"), found[name] == nil,
                          let text = (try? String(contentsOf: url, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines),
                          !text.isEmpty else { continue }
                    found[name] = text
                }
            }
        }
        return found.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
    }

    /// A ready-to-instruct prompt block, or "" when there are no notes.
    static func block() -> String {
        let entries = files
        guard !entries.isEmpty else {
            print("[Knowledge] no notes found in the Knowledge folder")
            return ""
        }
        print("[Knowledge] loaded \(entries.count) note file(s): \(entries.map(\.title).joined(separator: ", "))")
        var text = entries.map { "## \($0.title)\n\($0.text)" }.joined(separator: "\n\n")
        if text.count > characterBudget {
            text = String(text.prefix(characterBudget)) + "\n(Notes truncated to fit.)"
        }
        return """
        The app author's nutrition science notes follow. Treat them as the dietary rulebook and follow them strictly whenever you choose foods, portions or therapeutic additions (for example a tablespoon of a specific oil, or a seed-only meal). Everything is whole foods — never suggest processed, synthetic or supplement-pill products unless the notes say so. When a note conflicts with generic advice, the note wins.
        <nutrition_notes>
        \(text)
        </nutrition_notes>
        """
    }
}
