import XCTest
@testable import AssessmentCore

final class AssessmentCoreTests: XCTestCase {
    private func temporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    private func writeManifest(at directory: URL, id: String = "case-1", ready: Bool = false,
                               documentStatus: String = "manual_required") throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let json = """
        {
          "application": {"id": "\(id)", "reference": "TEST-REFERENCE", "address": "Example address",
                          "description": "Example proposal", "consultation_end_date": null},
          "documents": [{"id": "doc-1", "title": "Plans", "status": "\(documentStatus)",
                         "reason": "Missing", "pdf": "/old/checkout/documents/doc-1.pdf"}],
          "ready_for_review": \(ready)
        }
        """
        try Data(json.utf8).write(to: directory.appendingPathComponent("manifest.json"))
    }

    func testImportsExistingManifestLayoutAndReportsMalformedEntries() throws {
        let checkout = try temporaryDirectory()
        let applications = checkout.appendingPathComponent(".planning-data/applications")
        try writeManifest(at: applications.appendingPathComponent("case-1"))
        let bad = applications.appendingPathComponent("bad")
        try FileManager.default.createDirectory(at: bad, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: bad.appendingPathComponent("manifest.json"))

        let result = try ManifestImporter.load(from: checkout)
        XCTAssertEqual(result.cases.count, 1)
        XCTAssertEqual(result.cases[0].manifest.application.reference, "TEST-REFERENCE")
        XCTAssertFalse(result.cases[0].manifest.readyForReview)
        XCTAssertEqual(result.cases[0].manifest.documents[0].reason, "Missing")
        XCTAssertEqual(result.warnings.count, 1)
        XCTAssertEqual(try ManifestImporter.load(from: applications).cases.count, 1)
    }

    func testDuplicateIDsAreReportedAndNotMerged() throws {
        let checkout = try temporaryDirectory()
        let applications = checkout.appendingPathComponent("applications")
        try writeManifest(at: applications.appendingPathComponent("a"))
        try writeManifest(at: applications.appendingPathComponent("b"))
        let result = try ManifestImporter.load(from: checkout)
        XCTAssertEqual(result.cases.count, 1)
        XCTAssertTrue(result.warnings[0].contains("duplicate"))
    }

    func testPDFResolutionStaysInSelectedCheckout() throws {
        let checkout = try temporaryDirectory()
        let directory = checkout.appendingPathComponent("applications/case-1")
        try writeManifest(at: directory)
        let documents = directory.appendingPathComponent("documents")
        try FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)
        let local = documents.appendingPathComponent("doc-1.pdf")
        try Data("local".utf8).write(to: local)
        let item = try XCTUnwrap(ManifestImporter.load(from: checkout).cases.first)
        XCTAssertEqual(item.localPDF(for: item.manifest.documents[0]), local.resolvingSymlinksInPath())
        try FileManager.default.removeItem(at: local)
        let outside = checkout.appendingPathComponent("outside.pdf")
        try Data("outside".utf8).write(to: outside)
        try FileManager.default.createSymbolicLink(at: local, withDestinationURL: outside)
        XCTAssertNil(item.localPDF(for: item.manifest.documents[0]))
    }

    func testReadyFlagDoesNotHideMissingLocalPDF() throws {
        let checkout = try temporaryDirectory()
        let directory = checkout.appendingPathComponent("applications/case-1")
        try writeManifest(at: directory, ready: true, documentStatus: "downloaded")
        let item = try XCTUnwrap(ManifestImporter.load(from: checkout).cases.first)
        XCTAssertFalse(item.evidenceAvailable)
        var review = Review()
        review.status = .reviewed
        XCTAssertTrue(item.needsDiscussion(review))
        let documents = directory.appendingPathComponent("documents")
        try FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)
        try Data("%PDF".utf8).write(to: documents.appendingPathComponent("doc-1.pdf"))
        XCTAssertTrue(item.evidenceAvailable)
        XCTAssertFalse(item.needsDiscussion(review))
    }

    func testDraftOutlinesUseRecordedNotesAndMarkMissingInformation() throws {
        let checkout = try temporaryDirectory()
        try writeManifest(at: checkout.appendingPathComponent("applications/case-1"))
        let app = try XCTUnwrap(ManifestImporter.load(from: checkout).cases.first?.manifest.application)
        var review = Review()
        review.evidence = "Drawing 2, page 1"
        let letter = DraftOutline.representation(application: app, review: review)
        let post = DraftOutline.post(application: app, review: review)
        XCTAssertTrue(letter.contains("Drawing 2, page 1"))
        XCTAssertTrue(letter.contains("[Not yet recorded]"))
        XCTAssertTrue(post.contains("DRAFT FOR HUMAN REVIEW"))
        XCTAssertTrue(post.contains("[Check with the council]"))
    }

    func testReviewsPersistSeparatelyAndCorruptStoreFails() throws {
        let directory = try temporaryDirectory()
        let file = directory.appendingPathComponent("private/reviews.json")
        var review = Review()
        review.status = .furtherReview
        review.evidence = "Page 3 requires checking"
        review.letter = "Draft only"
        let reviews = ["/checkout/applications": ["case-1": review]]
        try ReviewStore.save(reviews, to: file)
        XCTAssertEqual(try ReviewStore.load(from: file), reviews)
        let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
        XCTAssertEqual(attributes[.posixPermissions] as? Int, 0o600)
        try Data("invalid".utf8).write(to: file)
        XCTAssertThrowsError(try ReviewStore.load(from: file))
    }

    func testMissingApplicationsDirectoryFails() throws {
        XCTAssertThrowsError(try ManifestImporter.load(from: temporaryDirectory()))
    }
}
