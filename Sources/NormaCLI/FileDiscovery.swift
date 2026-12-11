import NormaCore
import Foundation

enum FileDiscovery {
    /// Directories never searched: hidden ones (`.git`, `.build`, `.swiftpm`) and these, which
    /// hold build output or third-party code.
    static let skippedDirectories: Set<String> = [
        "DerivedData", "Pods", "Carthage", "SourcePackages", "checkouts", "node_modules",
    ]

    /// Swift files under the included paths and not under the excluded ones, relative to `root`,
    /// sorted and without duplicates.
    static func swiftFiles(root: URL, include: [String], exclude: [String]) -> [String] {
        var found = Set<String>()
        for path in include {
            let start = path == "." ? root : root.appendingPathComponent(path)
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: start.path, isDirectory: &isDirectory) else { continue }
            if !isDirectory.boolValue {
                if path.hasSuffix(".swift") { found.insert(path) }
                continue
            }
            walk(start, relative: path == "." ? "" : path + "/", into: &found)
        }
        return found
            .filter { file in !exclude.contains { ProjectPath.isWithin(file, $0) } }
            .sorted()
    }

    private static func walk(_ directory: URL, relative: String, into found: inout Set<String>) {
        let entries = (try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey], options: []
        )) ?? []
        for entry in entries {
            let name = entry.lastPathComponent
            let values = try? entry.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            if values?.isSymbolicLink == true { continue }
            if values?.isDirectory == true {
                if name.hasPrefix(".") || skippedDirectories.contains(name) { continue }
                walk(entry, relative: relative + name + "/", into: &found)
            } else if name.hasSuffix(".swift") {
                found.insert(relative + name)
            }
        }
    }
}
