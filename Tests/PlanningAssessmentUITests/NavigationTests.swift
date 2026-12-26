import AppKit
import SwiftUI
import XCTest
import AssessmentCore
@testable import PlanningAssessment

final class NavigationTests: XCTestCase {
    @MainActor
    func testLongProposalKeepsSidebarWithinWindow() throws {
        _ = NSApplication.shared
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let description = String(repeating: "A proposal with substantial explanatory detail. ", count: 60)
        for id in 0..<18 {
            let caseDir = directory.appendingPathComponent("applications/\(id)")
            try FileManager.default.createDirectory(at: caseDir, withIntermediateDirectories: true)
            let json = """
            {"application":{"id":"\(id)","reference":"CASE-\(id)","address":"Example street","description":"\(description)"},
             "documents":[],"ready_for_review":false}
            """
            try Data(json.utf8).write(to: caseDir.appendingPathComponent("manifest.json"))
        }
        let model = WorkspaceModel(storeURL: directory.appendingPathComponent("reviews.json"), defaults: nil)
        model.open(directory)
        let root = NSHostingView(rootView: ContentView(model: model).frame(minWidth: 1050, minHeight: 680))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1320, height: 850),
                              styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.titlebarAppearsTransparent = true
        window.contentView = root
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        settle()
        func views(_ view: NSView) -> [NSView] {
            [view] + view.subviews.flatMap(views)
        }
        for size in [NSSize(width: 1320, height: 850), NSSize(width: 1050, height: 680)] {
            window.setContentSize(size)
            settle()
            let split = try XCTUnwrap(views(root).compactMap { $0 as? NSSplitView }.first)
            let splitFrame = split.convert(split.bounds, to: root)
            XCTAssertEqual(splitFrame.height, root.bounds.height, accuracy: 1)
            XCTAssertEqual(splitFrame.minY, root.bounds.minY, accuracy: 1)

            let sidebar = try XCTUnwrap(views(root).first {
                String(describing: type(of: $0)).contains("SidebarStyleContext")
            })
            let controls = views(sidebar).filter { String(describing: type(of: $0)).contains("KeyViewProxy") }
            XCTAssertGreaterThanOrEqual(controls.count, 4)
            let buttons = try [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].map {
                try XCTUnwrap(window.standardWindowButton($0))
            }
            for control in controls {
                let frame = control.convert(control.bounds, to: nil)
                XCTAssertGreaterThanOrEqual(frame.minY, 0)
                XCTAssertLessThanOrEqual(frame.maxY, root.bounds.height - root.safeAreaInsets.top)
                for button in buttons {
                    XCTAssertFalse(frame.intersects(button.convert(button.bounds, to: nil)))
                }
            }
            XCTAssertTrue(views(root).contains {
                $0.accessibilityRole() == .staticText && ($0.accessibilityValue() as? String) == description
            })
        }
    }

    @MainActor
    func testNativeSelectionFilterAndDetailSections() throws {
        _ = NSApplication.shared
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        for id in ["one", "two"] {
            let caseDir = directory.appendingPathComponent("applications/\(id)")
            try FileManager.default.createDirectory(at: caseDir.appendingPathComponent("documents"), withIntermediateDirectories: true)
            let json = """
            {"application":{"id":"\(id)","reference":"CASE-\(id)","address":"\(id) street"},
             "documents":[{"id":"doc","status":"downloaded","pdf":"/old/documents/doc.pdf"}],
             "ready_for_review":true}
            """
            try Data(json.utf8).write(to: caseDir.appendingPathComponent("manifest.json"))
            try Data("%PDF".utf8).write(to: caseDir.appendingPathComponent("documents/doc.pdf"))
        }
        let manifest = directory.appendingPathComponent("applications/two/manifest.json")
        let originalManifest = try Data(contentsOf: manifest)
        let model = WorkspaceModel(storeURL: directory.appendingPathComponent("reviews.json"), defaults: nil)
        model.open(directory)
        model.update("one") { $0.summary = "ONE SUMMARY"; $0.evidence = "ONE EVIDENCE" }
        model.update("two") { $0.summary = "TWO SUMMARY"; $0.evidence = "TWO EVIDENCE" }
        let root = NSHostingView(rootView: ContentView(model: model).frame(minWidth: 1050, minHeight: 680))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1200, height: 800),
                              styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = root
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        settle()

        func views(_ view: NSView) -> [NSView] {
            [view] + view.subviews.flatMap(views)
        }
        func outline() throws -> NSOutlineView {
            try XCTUnwrap(views(root).compactMap { $0 as? NSOutlineView }.first)
        }
        func textAreas() -> [String] {
            views(root).filter { $0.accessibilityRole() == .textArea }
                .compactMap { $0.accessibilityValue() as? String }
        }
        func section(_ name: String) throws -> NSAccessibilityProtocol {
            for view in views(root) {
                for child in view.accessibilityChildren() ?? [] {
                    guard let group = child as? NSAccessibilityProtocol else { continue }
                    for child in group.accessibilityChildren() ?? [] {
                        if let element = child as? NSAccessibilityProtocol, element.accessibilityLabel() == name {
                            return element
                        }
                    }
                }
            }
            throw NSError(domain: "NavigationTests", code: 1, userInfo: [NSLocalizedDescriptionKey: "Missing section \(name)"])
        }

        XCTAssertEqual(try outline().selectedRow, 0)
        XCTAssertTrue(textAreas().contains("ONE SUMMARY"))
        try outline().deselectAll(nil)
        settle()
        XCTAssertEqual(try outline().selectedRow, -1)
        XCTAssertTrue(textAreas().isEmpty)
        try outline().selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        settle()
        XCTAssertTrue(textAreas().contains("ONE SUMMARY"))
        try outline().selectRowIndexes(IndexSet(integer: 1), byExtendingSelection: false)
        settle()
        XCTAssertEqual(try outline().selectedRow, 1)
        XCTAssertTrue(textAreas().contains("TWO SUMMARY"))
        XCTAssertFalse(textAreas().contains("ONE SUMMARY"))

        _ = try section("Evidence").accessibilityPerformPress()
        settle()
        XCTAssertTrue(textAreas().contains("TWO EVIDENCE"))
        let evidenceField = try XCTUnwrap(views(root).first {
            $0.accessibilityRole() == .textArea && ($0.accessibilityValue() as? String) == "TWO EVIDENCE"
        })
        evidenceField.setAccessibilityValue("TWO REVISED EVIDENCE")
        settle()
        XCTAssertEqual(model.review(for: "two").evidence, "TWO REVISED EVIDENCE")
        try outline().selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        settle()
        XCTAssertEqual(try outline().selectedRow, 0)
        XCTAssertEqual(try section("Evidence").accessibilityValue() as? Int, 1)
        XCTAssertTrue(textAreas().contains("ONE EVIDENCE"))
        try outline().selectRowIndexes(IndexSet(integer: 1), byExtendingSelection: false)
        settle()

        let search = try XCTUnwrap(views(root).compactMap { $0 as? NSTextField }.first)
        func setSearch(_ value: String) {
            search.stringValue = value
            NotificationCenter.default.post(name: NSControl.textDidChangeNotification, object: search)
            settle()
        }
        setSearch("one")
        XCTAssertEqual(try outline().selectedRow, 0)
        XCTAssertTrue(textAreas().contains("ONE EVIDENCE"))
        setSearch("")
        try outline().selectRowIndexes(IndexSet(integer: 1), byExtendingSelection: false)
        settle()
        XCTAssertEqual(try outline().selectedRow, 1)
        XCTAssertTrue(textAreas().contains("TWO REVISED EVIDENCE"))
        model.update("two") { $0.status = .reviewed }
        settle()
        XCTAssertEqual(try outline().numberOfRows, 1)
        XCTAssertEqual(try outline().selectedRow, 0)
        XCTAssertTrue(textAreas().contains("ONE EVIDENCE"))
        XCTAssertEqual(model.review(for: "two").summary, "TWO SUMMARY")
        XCTAssertEqual(model.review(for: "two").evidence, "TWO REVISED EVIDENCE")
        let saved = try ReviewStore.load(from: directory.appendingPathComponent("reviews.json"))
        let sourceKey = try ManifestImporter.applicationsDirectory(in: directory).path
        XCTAssertEqual(saved[sourceKey]?["two"]?.evidence, "TWO REVISED EVIDENCE")
        XCTAssertEqual(model.review(for: "one").evidence, "ONE EVIDENCE")
        let reopened = WorkspaceModel(storeURL: directory.appendingPathComponent("reviews.json"), defaults: nil)
        reopened.open(directory)
        XCTAssertEqual(reopened.review(for: "two").evidence, "TWO REVISED EVIDENCE")
        XCTAssertEqual(try Data(contentsOf: manifest), originalManifest)
        setSearch("does not exist")
        XCTAssertTrue(textAreas().isEmpty)
        setSearch("")
        XCTAssertEqual(try outline().selectedRow, 0)
        XCTAssertTrue(textAreas().contains("ONE EVIDENCE"))
    }

    @MainActor
    private func settle() {
        RunLoop.current.run(until: Date().addingTimeInterval(0.25))
    }
}
