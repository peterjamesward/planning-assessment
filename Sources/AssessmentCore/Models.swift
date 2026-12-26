import Foundation

public struct Application: Decodable, Identifiable, Sendable {
    public let id: String
    public let reference: String?
    public let address: String?
    public let description: String?
    public let applicationType: String?
    public let status: String?
    public let dateReceived: String?
    public let consultationEndDate: String?
    public let sourceURL: String?
    public let authorityName: String?
    public let ward: String?
    public let parentReference: String?

    enum CodingKeys: String, CodingKey {
        case id, reference, address, description, status, ward
        case applicationType = "application_type"
        case dateReceived = "date_received"
        case consultationEndDate = "consultation_end_date"
        case sourceURL = "source_url"
        case authorityName = "authority_name"
        case parentReference = "parent_reference"
    }
}

public struct SourceDocument: Decodable, Identifiable, Sendable {
    public let id: String
    public let title: String?
    public let documentType: String?
    public let status: String?
    public let reason: String?
    public let pdf: String?
    public let councilURL: String?

    enum CodingKeys: String, CodingKey {
        case id, title, status, reason, pdf
        case documentType = "document_type"
        case councilURL = "council_url"
    }
}

public struct Manifest: Decodable, Identifiable, Sendable {
    public let application: Application
    public let documents: [SourceDocument]
    public let readyForReview: Bool
    public let error: String?
    public var id: String { application.id }

    enum CodingKeys: String, CodingKey {
        case application, documents, error
        case readyForReview = "ready_for_review"
    }
}

public struct ImportedCase: Identifiable, Sendable {
    public let manifest: Manifest
    public let directory: URL
    public var id: String { manifest.id }

    public var evidenceAvailable: Bool {
        manifest.readyForReview && manifest.error == nil && !manifest.documents.isEmpty &&
        manifest.documents.allSatisfy { $0.status == "downloaded" && localPDF(for: $0) != nil }
    }

    public func needsDiscussion(_ review: Review) -> Bool {
        review.status != .reviewed || !evidenceAvailable
    }

    public func localPDF(for document: SourceDocument) -> URL? {
        guard let path = document.pdf, !path.isEmpty else { return nil }
        let name = URL(fileURLWithPath: path).lastPathComponent
        guard !name.isEmpty, name != ".", name != ".." else { return nil }
        let documents = directory.appendingPathComponent("documents", isDirectory: true).standardizedFileURL.resolvingSymlinksInPath()
        let file = documents.appendingPathComponent(name).standardizedFileURL.resolvingSymlinksInPath()
        guard file.deletingLastPathComponent() == documents,
              FileManager.default.fileExists(atPath: file.path) else { return nil }
        return file
    }
}

public enum ReviewStatus: String, Codable, CaseIterable, Identifiable, Sendable {
    case unassessed = "Unassessed"
    case furtherReview = "Further review"
    case objection = "Objection drafting"
    case reviewed = "Reviewed"
    public var id: String { rawValue }
}

public struct Review: Codable, Equatable, Sendable {
    public var status: ReviewStatus = .unassessed
    public var summary = ""
    public var evidence = ""
    public var policy = ""
    public var balance = ""
    public var nextSteps = ""
    public var letter = ""
    public var post = ""

    public init() {}
}

public enum DraftOutline {
    public static func representation(application: Application, review: Review) -> String {
        """
        DRAFT FOR HUMAN REVIEW — not submitted

        Re: \(application.reference ?? "[application reference]") — \(application.address ?? "[address]")

        Dear Planning Officer,

        [State the representation and the requested outcome after reviewing the evidence.]

        Evidence and uncertainties:
        \(filled(review.evidence))

        Verified policy and planning history:
        \(filled(review.policy))

        Planning balance, including benefits and limitations:
        \(filled(review.balance))

        [Check every citation, deadline and personal detail before submission.]
        """
    }

    public static func post(application: Application, review: Review) -> String {
        """
        DRAFT FOR HUMAN REVIEW — not published

        # \(application.address ?? "[Address]") — \(application.reference ?? "[application reference]")

        Proposal: \(application.description ?? "[Verify proposal]")
        Consultation deadline: \(application.consultationEndDate ?? "[Check with the council]")

        ## Review summary
        \(filled(review.summary))

        ## Evidence and limitations
        \(filled(review.evidence))

        ## Policy and planning balance
        \(filled(review.policy))
        \(filled(review.balance))

        ## Next steps
        \(filled(review.nextSteps))

        [Check sources, privacy and the current position before publication.]
        """
    }

    private static func filled(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "[Not yet recorded]" : text
    }
}
