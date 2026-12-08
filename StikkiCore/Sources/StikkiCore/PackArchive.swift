import Foundation

/// Rules for a pack zip before anything is extracted or deleted.
public enum PackArchive {
    public static func isValidID(_ id: String) -> Bool {
        id.range(of: "^[a-z0-9][a-z0-9_-]{0,63}$", options: .regularExpression) != nil
    }

    /// `..` and absolute paths are zip-slip. A name like `foo..bar` counts too.
    public static func isUnsafeEntry(_ name: String) -> Bool {
        if name.isEmpty { return true }
        if name.hasPrefix("/") || name.hasPrefix("\\") { return true }
        if name.range(of: "^[A-Za-z]:", options: .regularExpression) != nil { return true }
        let normalized = name.replacingOccurrences(of: "\\", with: "/")
        return normalized.contains("..")
    }

    /// `root/<id>` only when `id` is a single safe path component inside `root`.
    public static func childDirectory(root: URL, id: String) -> URL? {
        guard isValidID(id) else { return nil }
        let directory = root.appendingPathComponent(id, isDirectory: true)
        guard contains(directory, root: root) else { return nil }
        return directory
    }

    public static func contains(_ child: URL, root: URL) -> Bool {
        let rootPath = root.standardizedFileURL.path
        let childPath = child.standardizedFileURL.path
        let prefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
        return childPath.hasPrefix(prefix)
    }
}
