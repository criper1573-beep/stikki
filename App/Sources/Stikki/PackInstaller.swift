import Foundation
import StikkiCore

enum PackInstaller {
    enum Failure: Error { case unreadable, invalid }

    static func importZip(_ url: URL, into root: URL) throws -> LoadedPack {
        let names = try listEntries(url)
        guard !names.contains(where: PackArchive.isUnsafeEntry) else { throw Failure.invalid }
        let staging = root.appendingPathComponent(".import-\(UUID().uuidString)", isDirectory: true)
        guard PackArchive.contains(staging, root: root) else { throw Failure.invalid }
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: staging) }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = ["-xk", url.path, staging.path]
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Failure.unreadable }
        guard let source = findPack(staging), let loaded = PackLibrary.load(directory: source) else { throw Failure.invalid }
        guard let destination = PackArchive.childDirectory(root: root, id: loaded.manifest.id) else { throw Failure.invalid }
        if FileManager.default.fileExists(atPath: destination.path) {
            guard PackArchive.contains(destination, root: root) else { throw Failure.invalid }
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.moveItem(at: source, to: destination)
        guard let installed = PackLibrary.load(directory: destination) else { throw Failure.invalid }
        return LoadedPack(manifest: installed.manifest, root: installed.root, characters: installed.characters, origin: .user)
    }

    /// `unzip -Z1` lists names and does not extract. A listing failure refuses the archive.
    private static func listEntries(_ url: URL) throws -> [String] {
        let output = try run(["/usr/bin/unzip", "-Z1", url.path]) ?? run(["/usr/bin/zipinfo", "-1", url.path])
        guard let output else { throw Failure.unreadable }
        return output.split(whereSeparator: \.isNewline).map(String.init).filter { !$0.isEmpty }
    }

    private static func run(_ arguments: [String]) throws -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: arguments[0])
        process.arguments = Array(arguments.dropFirst())
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        return String(data: data, encoding: .utf8)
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
