import SwiftUI
import AppKit
import AssessmentCore

struct MeetingView: View {
    @ObservedObject var model: WorkspaceModel
    private var openCases: [ImportedCase] {
        model.cases.filter { $0.needsDiscussion(model.review(for: $0.id)) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Sub-committee").font(.caption.weight(.bold)).tracking(1.5).foregroundStyle(.secondary)
                    Text("Meeting overview").font(.largeTitle.bold())
                    Text("A shared starting point for the week's discussion.").foregroundStyle(.secondary)
                }
                HStack(spacing: 10) {
                    metric("Open", value: openCases.count, color: .blue)
                    metric("Further review", value: count(.furtherReview), color: .orange)
                    metric("Objection drafting", value: count(.objection), color: .red)
                }
                Text("Discussion queue").font(.title3.bold())
                if openCases.isEmpty {
                    ContentUnavailableView("No open applications", systemImage: "checkmark.circle",
                                           description: Text("Connect a checkout or change a review status to populate the queue."))
                }
                ForEach(openCases) { item in
                    let review = model.review(for: item.id)
                    VStack(alignment: .leading, spacing: 7) {
                        HStack {
                            Text(item.manifest.application.reference ?? "Reference unavailable").font(.headline)
                            Spacer()
                            Text(review.status.rawValue).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                        }
                        Text(item.manifest.application.address ?? "Address unavailable").font(.callout)
                        Text(review.summary.isEmpty ? "No review summary recorded." : review.summary)
                            .font(.callout).foregroundStyle(.secondary).lineLimit(4)
                        if !review.nextSteps.isEmpty {
                            Label(review.nextSteps, systemImage: "arrow.turn.down.right").font(.caption).lineLimit(3)
                        }
                        HStack {
                            Text("Deadline: \(item.manifest.application.consultationEndDate ?? "check council")")
                            Spacer()
                            if !item.evidenceAvailable { Text("Evidence incomplete").foregroundStyle(.orange) }
                        }.font(.caption).foregroundStyle(.secondary)
                    }.padding(15).frame(maxWidth: .infinity, alignment: .leading)
                        .glassEffect(.regular, in: .rect(cornerRadius: 14))
                }
                if !model.warnings.isEmpty {
                    Text("\(model.warnings.count) import warning(s): the queue may be incomplete. See Review queue.")
                        .font(.callout).foregroundStyle(.orange)
                }
            }.padding(28)
        }
    }

    private func count(_ status: ReviewStatus) -> Int {
        model.cases.filter { model.review(for: $0.id).status == status }.count
    }
    private func metric(_ name: String, value: Int, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(value)").font(.largeTitle.bold()).monospacedDigit().foregroundStyle(color)
            Text(name).font(.caption.weight(.medium)).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(16)
            .background(color.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
    }
}

struct MeetingDetail: View {
    @ObservedObject var model: WorkspaceModel
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Image(systemName: "person.3.sequence.fill").font(.largeTitle).foregroundStyle(.tint)
            Text("Make space for discussion").font(.title.bold())
            Text("The queue reflects locally recorded review statuses and notes, not an automated recommendation. Check deadlines and evidence with the council.")
                .foregroundStyle(.secondary)
            Button("Copy meeting brief", systemImage: "doc.on.doc") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(meetingBrief, forType: .string)
            }.disabled(model.cases.isEmpty)
            Text("The brief contains your notes. Review sensitive information before sharing.")
                .font(.caption).foregroundStyle(.secondary)
            Spacer()
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding(32)
    }
    private var meetingBrief: String {
        let open = model.cases.filter { $0.needsDiscussion(model.review(for: $0.id)) }
        let entries = open.map { item in
            let app = item.manifest.application
            let review = model.review(for: item.id)
            return """
            \(app.reference ?? "Reference unavailable") — \(app.address ?? "Address unavailable")
            Status: \(review.status.rawValue)
            Deadline: \(app.consultationEndDate ?? "check council")
            Evidence: \(item.evidenceAvailable ? "available; review not implied" : "incomplete")
            Summary: \(review.summary.isEmpty ? "Not recorded" : review.summary)
            Next steps: \(review.nextSteps.isEmpty ? "Not recorded" : review.nextSteps)
            """
        }
        let warning = model.warnings.isEmpty ? "" : "\nImport warnings: \(model.warnings.count); queue may be incomplete.\n"
        return "Planning assessment — meeting brief\nHuman review required; check deadlines and evidence.\n\(warning)\n" + entries.joined(separator: "\n\n")
    }
}
