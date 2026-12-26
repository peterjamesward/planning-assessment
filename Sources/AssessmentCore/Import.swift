import Foundation

public struct ImportResult: Sendable {
    public let cases: [ImportedCase]
    public let warnings: [String]
}

public enum ImportError: LocalizedError {
    case missingApplications
    public var errorDescription: String? {
        "No applications directory found. Select the planning-blog checkout, its .planning-data folder, or its applications folder."
    }
}

public enum ManifestImporter {
    public static func applicationsDirectory(in selected: URL) throws -> URL {
        let fm = FileManager.default
        let candidates = [
            selected.appendingPathComponent(".planning-data/applications", isDirectory: true),
            selected.appendingPathComponent("applications", isDirectory: true),
            selected.lastPathComponent == "applications" ? selected : selected.appendingPathComponent("__not_applications__")
        ]
        for candidate in candidates {
            var isDirectory: ObjCBool = false
            if fm.fileExists(atPath: candidate.path, isDirectory: &isDirectory), isDirectory.boolValue {
                return candidate.standardizedFileURL.resolvingSymlinksInPath()
            }
        }
        throw ImportError.missingApplications
    }

    public static func load(from selected: URL) throws -> ImportResult {
        let root = try applicationsDirectory(in: selected)
        let directories = try FileManager.default.contentsOfDirectory(
            at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]
        ).sorted { $0.lastPathComponent < $1.lastPathComponent }
        var cases: [ImportedCase] = []
        var warnings: [String] = []
        var ids = Set<String>()
        for directory in directories {
            guard try directory.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else { continue }
            let file = directory.appendingPathComponent("manifest.json")
            do {
                let manifest = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: file))
                guard !manifest.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    warnings.append("\(directory.lastPathComponent): application ID is empty.")
                    continue
                }
                guard ids.insert(manifest.id).inserted else {
                    warnings.append("\(directory.lastPathComponent): duplicate application ID \(manifest.id); skipped.")
                    continue
                }
                cases.append(ImportedCase(manifest: manifest, directory: directory))
            } catch {
                warnings.append("\(directory.lastPathComponent): \(error.localizedDescription)")
            }
        }
        return ImportResult(cases: cases, warnings: warnings)
    }
}

public enum ReviewStore {
    public static func load(from url: URL) throws -> [String: [String: Review]] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [:] }
        return try JSONDecoder().decode([String: [String: Review]].self, from: Data(contentsOf: url))
    }

    public static func save(_ reviews: [String: [String: Review]], to url: URL) throws {
        let directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(reviews).write(to: url, options: [.atomic, .completeFileProtectionUnlessOpen])
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}
