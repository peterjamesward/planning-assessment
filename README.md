# Planning Assessment

A macOS 26+ SwiftUI workspace for human review of planning applications and
sub-committee discussion. The native interface uses system materials and controls,
including the macOS liquid-glass appearance.

## Build and open

With Xcode and its command-line tools installed:

```sh
bash scripts/build-app.sh
open "dist/Planning Assessment.app"
```

The locally built app is unsigned; it is not a notarised distribution. For
development, `swift run PlanningAssessment` also launches it. Run `swift test`
for the core tests.

## Connect evidence

Choose a **stable local checkout** containing the existing planning-blog
`.planning-data/applications/<application-id>/manifest.json` output, or
choose its `.planning-data` or `applications` directory. Refresh after the
existing fetch workflow changes the checkout. The app reads the checkout but
does not run the fetcher, alter its manifests, download documents, or modify
blog posts. A missing or malformed manifest is shown as an import warning.
PDFs are opened from the selected application's `documents` directory, not
from an absolute path embedded in a manifest from another checkout.

The existing pipeline's `ready_for_review` means documents were acquired, not
that a human has reviewed them. Missing or blocked evidence needs resolution;
check council deadlines separately. The available manifest has no verified
pre-assessment score, so no score is displayed or inferred. A separate
planning-data repository/format was not available to establish another import
contract; select a checkout with the documented manifest format. Existing
blog posts and the retry ledger are not imported or linked by the app.

## Review and meetings

Choose an application, review source documents and record a summary, evidence,
policy, balance and next steps. Set the status manually; **Reviewed** is a
local workflow marker, not a council decision or proof of a complete
assessment. Prepare a representation and blog-post outline from the recorded
notes, draft in the app, or paste text prepared elsewhere. Outlines contain
placeholders where information is missing and cannot replace a completed
assessment. Copying is explicit; nothing is published or submitted.
Marking an item Reviewed requires the listed PDFs to be present; if they later
disappear, it returns to the open queue even if the review marker remains.
When filtering removes the selected application, the next visible application
is selected; clearing the list clears the detail. The selected detail section
stays open when switching applications.
Long proposals are abbreviated in the header; the full text is in Overview.
The meeting overview shows open items, recorded notes and evidence availability,
and can copy a brief for human review.

Planning Underdog links point to the current upstream instructions. The app
does **not** run AI or the skills, verify policies, formulate conclusions,
or connect directly to PlanNexus. Use the existing ingestion and assessment
workflow separately; verify all sources and outputs. Incomplete evidence must
not be represented as a completed assessment. This is not legal advice.

Reviews and drafts are saved separately in
`~/Library/Application Support/Planning Assessment/reviews.json`, keyed by
the selected applications directory and application ID. They may contain
sensitive information; protect and back up that file. Moving the checkout
creates a different workspace key; existing notes remain in the file but do
not automatically migrate. No cloud sync is configured. If the file cannot be
read, editing is disabled to avoid overwriting it. The source checkout is not
modified. Do not select or distribute a public repository as a place for
private review notes.
