import Foundation
import StikkiCore

enum PackInstaller {
    enum Failure: Error { case unreadable, invalid }

    static func importZip(_ url: URL, into root: URL) throws -> LoadedPack {
        let staging = root.appendingPathComponent(".import-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: staging) }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = ["-xk", url.path, staging.path]
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Failure.unreadable }
        guard let source = findPack(staging), let loaded = PackLibrary.load(directory: source) else { throw Failure.invalid }
        let destination = root.appendingPathComponent(loaded.manifest.id, isDirectory: true)
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.moveItem(at: source, to: destination)
        guard let installed = PackLibrary.load(directory: destination) else { throw Failure.invalid }
        return installed
    }

    private static func findPack(_ root: URL) -> URL? {
        if PackLibrary.load(directory: root) != nil { return root }
        guard let items = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
            return nil
        }
        for url in items {
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else { continue }
            if PackLibrary.load(directory: url) != nil { return url }
        }
        return nil
    }
}
