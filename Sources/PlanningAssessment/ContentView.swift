import SwiftUI
import AppKit
import AssessmentCore

private enum WorkspacePage: String, CaseIterable {
    case cases = "Review queue"
    case meeting = "Meeting overview"
}

struct ContentView: View {
    @ObservedObject var model: WorkspaceModel
    @State private var page: WorkspacePage = .cases
    @State private var filter = "Open"
    @State private var search = ""
    @State private var detailTab = "Overview"
    @State private var selectedID: String?

    private var listSelection: Binding<String?> {
        Binding(
            get: { selectedID },
            set: { value in
                if value != selectedID && (value != nil || page == .cases) { selectedID = value }
            }
        )
    }

    private var filteredCases: [ImportedCase] {
        model.cases.filter { item in
            let status = model.review(for: item.id).status
            let inFilter = filter == "All" || (filter == "Open" ? item.needsDiscussion(model.review(for: item.id)) : status.rawValue == filter)
            let text = [item.manifest.application.reference, item.manifest.application.address,
                        item.manifest.application.description].compactMap { $0 }.joined(separator: " ")
            return inFilter && (search.isEmpty || text.localizedCaseInsensitiveContains(search))
        }
    }

    var body: some View {
        NavigationSplitView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("PLANNING").font(.caption.weight(.bold)).tracking(2).foregroundStyle(.secondary)
                    Text("Assessment").font(.title2.bold())
                    Text("A considered view, together.").font(.callout).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12).padding(.top, 14)

                VStack(spacing: 4) {
                    sidebarButton(.cases, symbol: "square.stack.3d.up")
                    sidebarButton(.meeting, symbol: "person.3.sequence")
                }

                Divider()
                VStack(alignment: .leading, spacing: 8) {
                    Label("EVIDENCE CHECKOUT", systemImage: "externaldrive").font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                    Text(model.source?.deletingLastPathComponent().lastPathComponent ?? "Not connected")
                        .font(.callout.weight(.medium)).lineLimit(2)
                    Text("Read-only source · local review notes").font(.caption).foregroundStyle(.secondary)
                    Button(model.source == nil ? "Choose checkout…" : "Change checkout…") { model.chooseSource() }
                        .controlSize(.small)
                    if model.source != nil {
                        Button("Refresh evidence", systemImage: "arrow.clockwise") { model.refresh() }
                            .controlSize(.small)
                    }
                }
                .padding(.horizontal, 12)
                Spacer()
                Label("Human review required", systemImage: "hand.raised")
                    .font(.caption).foregroundStyle(.secondary).padding(12)
            }
            .padding(8)
            .navigationSplitViewColumnWidth(min: 210, ideal: 230)
        } content: {
            if page == .cases {
                VStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("Review queue").font(.title2.bold())
                            Spacer()
                            Text("\(filteredCases.count)").font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        TextField("Search reference or address", text: $search)
                            .textFieldStyle(.roundedBorder)
                        Picker("Show", selection: $filter) {
                            Text("Open").tag("Open")
                            Text("All").tag("All")
                            ForEach(ReviewStatus.allCases) { Text($0.rawValue).tag($0.rawValue) }
                        }
                        .labelsHidden()
                    }.padding()
                    Divider()
                    if model.source == nil {
                        ContentUnavailableView("Connect evidence", systemImage: "folder.badge.questionmark",
                                               description: Text("Choose a stable checkout to see its application manifests."))
                    } else if filteredCases.isEmpty {
                        ContentUnavailableView("No applications here", systemImage: "tray",
                                               description: Text("Change the filter or refresh the checkout."))
                    } else {
                        List(filteredCases, selection: listSelection) { item in
                            CaseRow(item: item, review: model.review(for: item.id)).tag(item.id)
                        }.listStyle(.sidebar)
                    }
                    if !model.warnings.isEmpty {
                        DisclosureGroup("\(model.warnings.count) import warning(s)") {
                            ScrollView { Text(model.warnings.joined(separator: "\n")).font(.caption).textSelection(.enabled) }
                                .frame(maxHeight: 120)
                        }.padding().foregroundStyle(.orange)
                    }
                }
                .navigationSplitViewColumnWidth(min: 280, ideal: 320)
            } else {
                MeetingView(model: model)
                    .navigationSplitViewColumnWidth(min: 400, ideal: 550)
            }
        } detail: {
            if page == .meeting {
                MeetingDetail(model: model)
            } else if let item = filteredCases.first(where: { $0.id == selectedID }) {
                CaseDetail(model: model, item: item, tab: $detailTab)
                    .id(DetailIdentity(source: model.source, caseID: item.id))
            } else {
                ContentUnavailableView("Select an application", systemImage: "doc.text.magnifyingglass",
                                       description: Text("Open an application to review its evidence and record your assessment."))
            }
        }
        .onChange(of: filteredCases.map(\.id), initial: true) { _, visibleIDs in
            if !visibleIDs.contains(where: { $0 == selectedID }) {
                selectedID = visibleIDs.first
            }
        }
        .alert("Planning Assessment", isPresented: Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )) {
            Button("OK") { model.errorMessage = nil }
        } message: { Text(model.errorMessage ?? "") }
    }

    private struct DetailIdentity: Hashable {
        let source: URL?
        let caseID: String
    }

    private func sidebarButton(_ target: WorkspacePage, symbol: String) -> some View {
        Button {
            page = target
        } label: {
            Label(target.rawValue, systemImage: symbol)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 8).padding(.horizontal, 10)
                .background(page == target ? Color.accentColor.opacity(0.16) : .clear, in: RoundedRectangle(cornerRadius: 9))
        }.buttonStyle(.plain)
    }
}

private struct CaseRow: View {
    let item: ImportedCase
    let review: Review
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(item.manifest.application.reference ?? "Reference unavailable").font(.headline)
                Spacer()
                Circle().fill(item.evidenceAvailable ? Color.teal : Color.orange).frame(width: 7, height: 7)
            }
            Text(item.manifest.application.address ?? "Address unavailable").font(.callout).lineLimit(2)
            HStack {
                Text(review.status.rawValue)
                Spacer()
                Text(item.evidenceAvailable ? "Evidence available" : "Evidence incomplete")
            }.font(.caption).foregroundStyle(.secondary)
        }.padding(.vertical, 5)
    }
}

private struct CaseDetail: View {
    @ObservedObject var model: WorkspaceModel
    let item: ImportedCase
    @Binding var tab: String
    private var app: Application { item.manifest.application }
    private var review: Review { model.review(for: item.id) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(app.reference ?? "Reference unavailable").font(.caption.weight(.bold))
                            .foregroundStyle(.tint)
                        Text(app.address ?? "Address unavailable").font(.title2.bold())
                        Text(app.description ?? "Proposal unavailable").foregroundStyle(.secondary).lineLimit(3)
                    }
                    Spacer(minLength: 20)
                    Picker("Review status", selection: statusBinding) {
                        ForEach(ReviewStatus.allCases) { status in
                            Text(status.rawValue).tag(status)
                                .disabled(status == .reviewed && !item.evidenceAvailable)
                        }
                    }.labelsHidden().frame(width: 165).disabled(!model.storeAvailable)
                }
                HStack(spacing: 16) {
                    Label("Deadline: \(app.consultationEndDate ?? "check council")", systemImage: "calendar")
                    Label(item.evidenceAvailable ? "Documents available, not reviewed" : "Evidence incomplete", systemImage: "doc.text")
                }.font(.caption).foregroundStyle(.secondary)
            }.padding(24)
            Divider()
            Picker("Section", selection: $tab) {
                ForEach(["Overview", "Evidence", "Drafts"], id: \.self) { Text($0).tag($0) }
            }.pickerStyle(.segmented).padding(.horizontal, 24).padding(.top, 16)
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if tab == "Overview" { overview }
                    if tab == "Evidence" { evidence }
                    if tab == "Drafts" { drafts }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(24)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var statusBinding: Binding<ReviewStatus> {
        Binding(get: { review.status }, set: { value in model.update(item.id) { $0.status = value } })
    }
    private func binding(_ keyPath: WritableKeyPath<Review, String>) -> Binding<String> {
        Binding(get: { review[keyPath: keyPath] }, set: { value in model.update(item.id) { $0[keyPath: keyPath] = value } })
    }

    private var overview: some View {
        VStack(alignment: .leading, spacing: 18) {
            Notice(title: "Pre-assessment score unavailable",
                   text: "The current manifest does not contain a verified score. Review status is your own decision, not an automated assessment.",
                   symbol: "sparkle.magnifyingglass", color: .blue)
            if !item.evidenceAvailable {
                Notice(title: "Do not treat this as a complete assessment",
                       text: item.manifest.error ?? "The evidence listing is incomplete, blocked or empty. Check the source and resolve gaps before drawing conclusions.",
                       symbol: "exclamationmark.triangle", color: .orange)
            }
            GroupBox("Application") {
                VStack(alignment: .leading, spacing: 8) {
                    if let proposal = app.description, !proposal.isEmpty {
                        Text("Proposal").foregroundStyle(.secondary)
                        Text(proposal).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                        Divider()
                    }
                    detail("Authority", app.authorityName)
                    detail("Ward", app.ward)
                    detail("Type", app.applicationType)
                    detail("Received", app.dateReceived)
                    detail("Council status", app.status)
                    if let parent = app.parentReference { detail("Parent reference", parent) }
                    if let url = webURL(app.sourceURL) { Link("Open council application", destination: url) }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(4)
            }
            editor("Review summary", hint: "Record the decision, its limits and why it is proportionate.", text: binding(\.summary))
            editor("Next steps", hint: "Record missing information, an owner or a meeting action.", text: binding(\.nextSteps))
        }
    }

    private var evidence: some View {
        VStack(alignment: .leading, spacing: 18) {
            Notice(title: "Evidence first", text: "Open and review every relevant page, including drawings. A downloaded document is not a reviewed document. Verify current adopted policy and reconstruct the baseline for amendments.", symbol: "checklist", color: .teal)
            Text("Source documents · \(item.manifest.documents.count)").font(.headline)
            if item.manifest.documents.isEmpty { Text("No documents listed. Check the source manifest and council portal.").foregroundStyle(.secondary) }
            ForEach(item.manifest.documents) { document in
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(document.title ?? document.documentType ?? "Untitled document").fontWeight(.medium)
                        Spacer()
                        if let file = item.localPDF(for: document) {
                            Button("Open PDF") { NSWorkspace.shared.open(file) }
                        }
                        if let url = webURL(document.councilURL) { Link("Council", destination: url) }
                    }
                    Text([document.status ?? "Status unavailable", document.reason].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary)
                    if document.pdf != nil && item.localPDF(for: document) == nil {
                        Text("Local PDF unavailable in this checkout.").font(.caption).foregroundStyle(.orange)
                    }
                }.padding(12).background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 10))
            }
            editor("Evidence and uncertainties", hint: "Cite the document, page and what it shows; distinguish gaps from harm.", text: binding(\.evidence))
            editor("Policy and planning history", hint: "Record verified adopted policies, sources, dates and any amendment baseline.", text: binding(\.policy))
            editor("Planning balance", hint: "Weigh evidenced harms, benefits and unresolved questions without assuming an outcome.", text: binding(\.balance))
            GroupBox("Planning Underdog guidance") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Use the current upstream skills in a separate AI session. This app does not execute them or verify their conclusions.").foregroundStyle(.secondary)
                    HStack {
                        Link("Triage", destination: URL(string: "https://github.com/SeagullTwo/uk-planning-skills/tree/main/application-triage")!)
                        Link("Policy", destination: URL(string: "https://github.com/SeagullTwo/uk-planning-skills/tree/main/policy-compliance-assessment")!)
                        Link("Balance", destination: URL(string: "https://github.com/SeagullTwo/uk-planning-skills/tree/main/planning-balance")!)
                        Link("Representation", destination: URL(string: "https://github.com/SeagullTwo/uk-planning-skills/tree/main/policy-representation")!)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(4)
            }
        }
    }

    private var drafts: some View {
        VStack(alignment: .leading, spacing: 18) {
            Notice(title: "Drafts stay here", text: "Write or paste reviewed text below. Nothing is published or submitted. Check evidence, policy, privacy and consultation dates before copying a draft elsewhere.", symbol: "pencil.and.outline", color: .blue)
            draftEditor("Representation / objection", keyPath: \.letter, text: review.letter,
                        outline: { DraftOutline.representation(application: app, review: review) })
            draftEditor("Blog post", keyPath: \.post, text: review.post,
                        outline: { DraftOutline.post(application: app, review: review) })
        }
    }

    private func draftEditor(_ title: String, keyPath: WritableKeyPath<Review, String>, text: String,
                             outline: @escaping () -> String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                Button("Prepare outline") { model.update(item.id) { $0[keyPath: keyPath] = outline() } }
                    .disabled(!text.isEmpty || !model.storeAvailable)
                Button("Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                }.disabled(text.isEmpty)
            }
            TextEditor(text: binding(keyPath)).font(.body).frame(minHeight: 220)
                .padding(5).background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 9))
                .disabled(!model.storeAvailable)
        }
    }

    private func editor(_ title: String, hint: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            Text(hint).font(.caption).foregroundStyle(.secondary)
            TextEditor(text: text).frame(minHeight: 95)
                .padding(5).background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 9))
                .disabled(!model.storeAvailable)
        }
    }
    private func detail(_ name: String, _ value: String?) -> some View {
        HStack(alignment: .top) {
            Text(name).foregroundStyle(.secondary).frame(width: 115, alignment: .leading)
            Text(value?.isEmpty == false ? value! : "Not available").textSelection(.enabled)
        }
    }
}

private struct Notice: View {
    let title: String
    let text: String
    let symbol: String
    let color: Color
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.title3).foregroundStyle(color)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }.padding(15).background(color.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))
    }
}

private func webURL(_ string: String?) -> URL? {
    guard let string, let url = URL(string: string), ["http", "https"].contains(url.scheme?.lowercased() ?? ""), url.host != nil else { return nil }
    return url
}
