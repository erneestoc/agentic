# Phase 6: Document Processing - Context

**Gathered:** 2026-01-23
**Status:** Ready for planning

<domain>
## Phase Boundary

Extract text from documents (PDFs, images) for workflow processing. Users can configure an Extract Text node that receives documents via file reference or URL, processes them through a configurable OCR/extraction provider, and returns structured text output. Document editing, annotation, and generation are separate phases.

</domain>

<decisions>
## Implementation Decisions

### Document sources
- Support both file references from context AND URL downloads
- 10 MB maximum file size
- For PDFs: try native text extraction first, fall back to OCR for scanned pages
- Image formats: Claude's discretion based on library support

### OCR provider
- Configurable provider via credential system
- Support: AWS Textract, Google Vision, LLM-based (Claude/ChatGPT vision), other vision-capable LLMs
- User selects provider in node config, credentials retrieved from credential system
- Auto-detect language (no manual configuration required)
- Best effort handwriting recognition (accuracy varies by provider)
- Best effort on low-quality scans — extract what's readable, don't fail

### Output structure
- Support multiple output modes (node config):
  - Plain text (concatenated)
  - Structured by page (array of page objects)
  - JSON schema output (user-defined schema)
- Include metadata: page count, provider used, processing time, confidence scores if available
- Page delimiters in plain text: Claude's discretion
- Best effort markdown formatting for detected structure (headers, lists, tables)

### Error handling
- Corrupted/unreadable files: node config decides (fail or return empty with warning)
- Password-protected PDFs: fail with clear error message (password support deferred)
- Unsupported formats: fail with list of supported formats
- Provider failures: retry with backoff (2-3 attempts) before failing

### Claude's Discretion
- Specific image formats to support beyond common ones
- Page delimiter style in plain text output
- Retry timing and backoff strategy
- How to structure confidence scores in metadata

</decisions>

<specifics>
## Specific Ideas

- Provider flexibility is key — different users have different cloud vendor preferences
- LLM-based OCR (Claude/GPT-4 vision) is a valid extraction approach alongside traditional OCR
- Node should integrate with existing credential system for provider API keys

</specifics>

<deferred>
## Deferred Ideas

- Password-protected PDF support — add password field to node config later
- Document editing/annotation — separate capability
- Document generation (creating PDFs) — separate phase

</deferred>

---

*Phase: 06-document-processing*
*Context gathered: 2026-01-23*
