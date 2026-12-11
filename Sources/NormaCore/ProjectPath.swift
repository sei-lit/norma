/// Paths inside the project, always relative to the project root with `/` separators.
public enum ProjectPath {
    /// Returns the normalized form (`./App/` → `App`, `.` for the root), or `nil` when the path
    /// is absolute or leaves the project.
    public static func normalize(_ raw: String) -> String? {
        if raw.hasPrefix("/") || raw.isEmpty { return nil }
        var parts: [Substring] = []
        for part in raw.split(separator: "/", omittingEmptySubsequences: true) {
            if part == "." { continue }
            if part == ".." { return nil }
            parts.append(part)
        }
        return parts.isEmpty ? "." : parts.joined(separator: "/")
    }

    /// Whether `path` is `prefix` itself or inside it. `.` contains everything.
    public static func isWithin(_ path: String, _ prefix: String) -> Bool {
        prefix == "." || path == prefix || path.hasPrefix(prefix + "/")
    }
}
