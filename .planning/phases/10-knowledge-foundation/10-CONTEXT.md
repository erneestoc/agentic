# Phase 10: Knowledge Foundation - Context

**Gathered:** 2026-01-25
**Status:** Ready for planning

<domain>
## Phase Boundary

Users can build knowledge bases from documents — upload PDFs, text files, and markdown, with automatic chunking/embedding and org-level isolation. This phase covers upload, processing, viewing, and deleting knowledge sources. Querying knowledge from workflows is Phase 11.

</domain>

<decisions>
## Implementation Decisions

### Document Upload UX
- Drag-drop zone with file picker fallback (large drop area, click to browse)
- Batch upload supported — users can select/drop multiple files
- Per-file progress bars showing upload % then processing status
- Each file tracked individually through the pipeline

### Knowledge Source Organization
- Accessible from BOTH dedicated sidebar section AND within workflow editor
- Top-level "Knowledge Bases" nav item for management
- Quick access when configuring knowledge nodes in workflows

### Processing Feedback
- Detailed processing stages: "Uploading" → "Extracting text" → "Chunking" → "Embedding" → "Ready"
- Background processing — user can navigate away, status updates when they return
- Show error with retry option when processing fails (display reason, let user retry or delete)
- Show chunk count after processing: "Document processed into 47 chunks"

### Content Sanitization
- Strip suspicious patterns silently (no user notification)
- Audit log for admin visibility into sanitization events
- Users may not know why malicious content is in their documents — process anyway

### Claude's Discretion
- File size limits display (before upload vs on error)
- Flat list vs folders for knowledge source organization
- Metadata density in knowledge sources list (rich vs minimal)
- Whether source names are editable after upload
- HTML handling in documents (strip all vs preserve safe tags)
- Rejection threshold for severely malicious documents

</decisions>

<specifics>
## Specific Ideas

No specific requirements — open to standard approaches. The key insight is that users should be able to navigate away during processing and return to see status updates.

</specifics>

<deferred>
## Deferred Ideas

None — discussion stayed within phase scope.

</deferred>

---

*Phase: 10-knowledge-foundation*
*Context gathered: 2026-01-25*
