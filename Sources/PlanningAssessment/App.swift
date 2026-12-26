import SwiftUI
import AppKit
import AssessmentCore

@main
struct PlanningAssessmentApp: App {
    @StateObject private var model = WorkspaceModel()

    var body: some Scene {
        WindowGroup {
            ContentView(model: model)
                .frame(minWidth: 1050, minHeight: 680)
        }
        .windowStyle(.automatic)
        .defaultSize(width: 1320, height: 850)
    }
}

@MainActor
final class WorkspaceModel: ObservableObject {
    @Published var cases: [ImportedCase] = []
    @Published var warnings: [String] = []
    @Published var source: URL?
    @Published var errorMessage: String?
    @Published var reviews: [String: [String: Review]] = [:]
    @Published var storeAvailable = false

    private let storeURL: URL
    private let defaults: UserDefaults?
    private var sourceKey: String { source?.path ?? "" }

    init(storeURL: URL? = nil, defaults: UserDefaults? = .standard) {
        self.storeURL = storeURL ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Planning Assessment/reviews.json")
        self.defaults = defaults
        do {
            reviews = try ReviewStore.load(from: self.storeURL)
            storeAvailable = true
        } catch {
            errorMessage = "Review data could not be loaded. Editing is disabled to protect it: \(error.localizedDescription)"
        }
        if let path = defaults?.string(forKey: "sourcePath") {
            open(URL(fileURLWithPath: path))
        }
    }

    func chooseSource() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Open checkout"
        panel.message = "Choose the stable planning-blog checkout, .planning-data, or applications folder. It will only be read."
        if panel.runModal() == .OK, let url = panel.url { open(url) }
    }

    func open(_ url: URL) {
        do {
            let root = try ManifestImporter.applicationsDirectory(in: url)
            let result = try ManifestImporter.load(from: root)
            source = root
            defaults?.set(root.path, forKey: "sourcePath")
            cases = result.cases
            warnings = result.warnings
        } catch {
            errorMessage = "Could not open the evidence checkout: \(error.localizedDescription)"
        }
    }

    func refresh() { if let source { open(source) } }
    func review(for id: String) -> Review { reviews[sourceKey]?[id] ?? Review() }

    func update(_ id: String, _ change: (inout Review) -> Void) {
        guard storeAvailable, source != nil else { return }
        var review = review(for: id)
        change(&review)
        var next = reviews
        next[sourceKey, default: [:]][id] = review
        do {
            try ReviewStore.save(next, to: storeURL)
            reviews = next
        } catch {
            errorMessage = "Your last edit was not saved: \(error.localizedDescription)"
        }
    }
}
