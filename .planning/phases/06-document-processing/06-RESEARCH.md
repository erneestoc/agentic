# Phase 6: Document Processing - Research

**Researched:** 2026-01-23
**Domain:** Document text extraction (PDF, images) with OCR
**Confidence:** MEDIUM

## Summary

This phase implements an Extract Text node processor that converts documents (PDFs and images) into text for workflow processing. The implementation requires a provider-based architecture where multiple OCR/extraction backends (AWS Textract, Google Cloud Vision, LLM-based vision APIs, Tesseract) can be configured via the existing credential system.

The core challenge is building a flexible extraction pipeline that:
1. Detects document type (PDF vs image)
2. For PDFs: attempts native text extraction first, falls back to OCR for scanned pages
3. Routes to the configured provider for OCR operations
4. Returns structured output (plain text, by-page, or JSON schema)

**Primary recommendation:** Build a provider-agnostic ExtractText node processor with adapters for each OCR provider. Use LLM-based vision APIs (Claude, GPT-4) as the primary OCR approach due to their superior accuracy on complex documents and existing LLM infrastructure in the codebase.

## Standard Stack

The established libraries/tools for this domain:

### Core

| Library | Version | Purpose | Why Standard |
|---------|---------|---------|--------------|
| `aws` | ~> 1.0 | AWS Textract integration | Official aws-beam Elixir client for AWS services |
| `google_api_vision` | ~> 0.26 | Google Cloud Vision OCR | Official Google-generated Elixir client |
| `req` | ~> 0.5 | HTTP client for LLM vision APIs | Already in project, handles base64 image requests |

### Supporting

| Library | Version | Purpose | When to Use |
|---------|---------|---------|-------------|
| `pdf_extractor` | ~> 0.5 | Native PDF text extraction | PDF text layer extraction (non-scanned) |
| `pdf2image` | ~> 0.1 | PDF to image conversion | Converting PDF pages for OCR (requires Ghostscript) |
| `tesseract_ocr` | ~> 0.1.5 | Local Tesseract OCR | Self-hosted OCR without cloud dependency |

### Alternatives Considered

| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| pdf_extractor (Python/pdfplumber) | ex_pdf_poppler | Both require system deps; pdf_extractor is more actively maintained |
| LLM Vision OCR | Tesseract local | LLM better accuracy, Tesseract cheaper but lower quality on complex docs |
| AWS Textract | Google Vision | Similar capabilities; user preference on cloud vendor |

**Installation:**
```elixir
# Add to mix.exs deps
{:aws, "~> 1.0"},
{:google_api_vision, "~> 0.26"},
{:pdf_extractor, "~> 0.5"},
{:pdf2image, "~> 0.1"}

# System dependencies (production deployment)
# - Ghostscript (for pdf2image)
# - Python + pdfplumber (for pdf_extractor)
# - Tesseract OCR binary (if using tesseract_ocr)
```

## Architecture Patterns

### Recommended Project Structure

```
lib/agentic/
├── document_processing/
│   ├── document_processor.ex      # Main orchestration module
│   ├── document_type.ex           # Type detection (PDF vs image)
│   ├── pdf_handler.ex             # PDF-specific logic (native text + OCR fallback)
│   └── providers/
│       ├── behaviour.ex           # Provider behaviour
│       ├── aws_textract.ex        # AWS Textract adapter
│       ├── google_vision.ex       # Google Cloud Vision adapter
│       ├── llm_vision.ex          # Claude/GPT-4 vision adapter
│       └── tesseract.ex           # Local Tesseract adapter
├── executions/node_processors/
│   └── extract_text.ex            # Node processor implementation
```

### Pattern 1: Provider Behaviour

**What:** Define a behaviour for OCR providers with consistent interface
**When to use:** All provider implementations
**Example:**
```elixir
# Source: Project pattern from existing Agentic.LLM.Behaviour
defmodule Agentic.DocumentProcessing.Providers.Behaviour do
  @moduledoc "Behaviour for document OCR/extraction providers."

  @type extraction_result :: %{
    text: String.t(),
    pages: list(map()),
    metadata: map(),
    confidence: float() | nil
  }

  @callback extract_text(binary(), keyword()) :: {:ok, extraction_result()} | {:error, term()}
  @callback supported_formats() :: list(String.t())
end
```

### Pattern 2: LLM Vision Integration

**What:** Send images to LLM APIs with vision capability for OCR
**When to use:** Claude Anthropic adapter or OpenAI compatible providers
**Example:**
```elixir
# Source: https://platform.claude.com/docs/en/build-with-claude/vision
# Anthropic vision API message format
%{
  role: "user",
  content: [
    %{
      type: "image",
      source: %{
        type: "base64",
        media_type: "image/png",  # or image/jpeg
        data: base64_encoded_image
      }
    },
    %{
      type: "text",
      text: "Extract all text from this image. Return the text exactly as it appears."
    }
  ]
}
```

### Pattern 3: PDF Extraction Pipeline

**What:** Try native text extraction first, fall back to OCR
**When to use:** Processing PDF documents
**Example:**
```elixir
# Source: Common PDF processing pattern
def extract_from_pdf(pdf_binary, opts) do
  # Step 1: Try native text extraction
  case PdfExtractor.extract_text(pdf_binary) do
    {:ok, text} when byte_size(text) > 100 ->
      # Has substantial text layer
      {:ok, %{text: text, method: :native}}

    _ ->
      # Scanned/image PDF - convert pages to images and OCR
      with {:ok, images} <- pdf_to_images(pdf_binary),
           {:ok, results} <- ocr_pages(images, opts) do
        {:ok, %{text: combine_pages(results), method: :ocr, pages: results}}
      end
  end
end
```

### Anti-Patterns to Avoid

- **Hardcoding provider logic:** Always use the provider behaviour for extensibility
- **Synchronous large file processing:** Use Task.async or background jobs for files > 1MB
- **Ignoring file validation:** Always validate file size (10MB limit) and format before processing
- **Silent failures on partial extraction:** Return warnings/metadata about extraction quality

## Don't Hand-Roll

Problems that look simple but have existing solutions:

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| PDF text extraction | Custom PDF parser | pdf_extractor/pdfplumber | PDF format is complex, many edge cases |
| PDF to image conversion | Manual page rendering | pdf2image + Ghostscript | Handles all PDF variants correctly |
| Image format detection | Magic byte checking | MIME type from upload + validation | Req handles content-type; validate in node |
| Base64 encoding | Manual encoding | :base64.encode/1 | Erlang stdlib, correct and efficient |
| Retry with backoff | Custom retry loop | Req retry middleware | Already configured in project |

**Key insight:** Document processing is full of edge cases (corrupted files, password protection, mixed content, encoding issues). Use established libraries that handle these gracefully rather than discovering them in production.

## Common Pitfalls

### Pitfall 1: Assuming PDFs Have Text Layers

**What goes wrong:** Calling native text extraction on scanned PDFs returns empty or garbage
**Why it happens:** Scanned documents are image-only; no selectable text exists
**How to avoid:** Always implement the fallback pattern: try native extraction, check result quality, fall back to OCR
**Warning signs:** Empty text results, very short text from multi-page docs, garbled characters

### Pitfall 2: LLM Vision Token Costs

**What goes wrong:** Unexpectedly high API costs for document processing
**Why it happens:** High-resolution images consume many tokens (up to 1600 tokens per image)
**How to avoid:**
- Resize images to max 1568px on longest edge before sending
- Use appropriate detail level (low for simple text, high for complex layouts)
- Track and surface token usage in metadata
**Warning signs:** Large bills, slow processing times

### Pitfall 3: File Size Memory Exhaustion

**What goes wrong:** OOM errors or long processing times
**Why it happens:** Loading entire large PDFs into memory, especially when converting to images
**How to avoid:**
- Enforce 10MB file size limit at node entry
- Stream file processing where possible
- Use temporary files for intermediate steps
**Warning signs:** Memory usage spikes, timeout errors

### Pitfall 4: Provider Authentication Failures

**What goes wrong:** Extraction fails silently or with cryptic errors
**Why it happens:** Invalid/expired credentials, wrong region configuration
**How to avoid:**
- Validate credential format on node configuration save
- Surface clear error messages on auth failures
- Test credentials before first use
**Warning signs:** 401/403 errors, "invalid signature" messages

### Pitfall 5: Mixed Content PDFs

**What goes wrong:** Some pages extract well, others return garbage
**Why it happens:** PDF has both native text pages and scanned image pages
**How to avoid:** Process page-by-page, detect which pages need OCR
**Warning signs:** Inconsistent quality across pages in same document

## Code Examples

Verified patterns from official sources:

### AWS Textract Document Detection

```elixir
# Source: https://hexdocs.pm/aws/AWS.Textract.html
defmodule Agentic.DocumentProcessing.Providers.AWSTextract do
  @behaviour Agentic.DocumentProcessing.Providers.Behaviour

  def extract_text(image_binary, opts) do
    client = build_client(opts[:credential])

    input = %{
      "Document" => %{
        "Bytes" => :base64.encode(image_binary)
      }
    }

    case AWS.Textract.detect_document_text(client, input) do
      {:ok, %{"Blocks" => blocks}, _} ->
        text = blocks
          |> Enum.filter(&(&1["BlockType"] == "LINE"))
          |> Enum.map(&(&1["Text"]))
          |> Enum.join("\n")

        {:ok, %{text: text, confidence: extract_confidence(blocks)}}

      {:error, reason} ->
        {:error, {:textract_error, reason}}
    end
  end
end
```

### Claude Vision OCR

```elixir
# Source: https://platform.claude.com/docs/en/build-with-claude/vision
defmodule Agentic.DocumentProcessing.Providers.LLMVision do
  @behaviour Agentic.DocumentProcessing.Providers.Behaviour

  alias Agentic.LLM

  @extraction_prompt """
  Extract all text from this image exactly as it appears.
  Preserve the original formatting, including:
  - Line breaks and paragraph structure
  - Headers and section titles
  - List items and bullet points
  - Table structure (if present)

  Return only the extracted text, no commentary.
  """

  def extract_text(image_binary, opts) do
    media_type = opts[:media_type] || "image/png"
    base64_image = :base64.encode(image_binary)

    messages = [
      %{
        role: "user",
        content: [
          %{
            type: "image",
            source: %{
              type: "base64",
              media_type: media_type,
              data: base64_image
            }
          },
          %{type: "text", text: @extraction_prompt}
        ]
      }
    ]

    config = build_llm_config(opts[:credential])

    case LLM.chat_with_config("anthropic", config, messages, max_tokens: 4096) do
      {:ok, %{content: text}} ->
        {:ok, %{text: text, confidence: nil}}

      {:error, reason} ->
        {:error, {:llm_error, reason}}
    end
  end
end
```

### Node Processor Integration

```elixir
# Source: Project pattern from existing node processors
defmodule Agentic.Executions.NodeProcessors.ExtractText do
  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  alias Agentic.Credentials
  alias Agentic.DocumentProcessing.DocumentProcessor

  @impl true
  def execute(node, context) do
    config = node.config

    # Get document from context or URL
    with {:ok, document} <- get_document(config, context),
         {:ok, credential} <- get_credential(config),
         {:ok, result} <- DocumentProcessor.process(document, %{
           provider: config["provider"],
           credential: credential,
           output_mode: config["output_mode"] || "plain_text",
           on_error: config["on_error"] || "fail"
         }) do
      {:ok, format_output(result, config)}
    else
      {:error, reason} ->
        handle_error(reason, config)
    end
  end

  defp get_document(config, context) do
    cond do
      url = config["document_url"] ->
        download_document(render_template(url, context))

      path = config["document_path"] ->
        get_from_context(context, path)

      true ->
        {:error, "No document source configured"}
    end
  end
end
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| Tesseract-only OCR | LLM Vision APIs | 2023-2024 | Much better accuracy on complex layouts, tables |
| Single OCR provider | Multi-provider with fallback | 2024-2025 | Reliability, vendor flexibility |
| Text-only extraction | Structured data extraction | 2024-2025 | JSON schema output for downstream processing |

**Deprecated/outdated:**
- Python 2.x PDF libraries: All modern libraries require Python 3.7+
- Google Cloud Vision v1 API: Use v1p4beta1 or latest for full features

## Open Questions

Things that couldn't be fully resolved:

1. **pdf_extractor Python dependency management**
   - What we know: Uses pythonx to bridge Elixir/Python
   - What's unclear: How to ensure pdfplumber is installed in production deployments
   - Recommendation: Consider Docker-based deployment with Python pre-installed, or use pure-Elixir alternatives

2. **System dependency installation for Ghostscript**
   - What we know: pdf2image requires Ghostscript for PDF rendering
   - What's unclear: Best deployment strategy for production
   - Recommendation: Document deployment requirements; consider LLM-only approach for simpler ops

3. **Credential provider types to add**
   - What we know: Current providers are `~w(openai anthropic lm_studio whatsapp smtp imap generic)`
   - What's unclear: Should we add `aws_textract`, `google_vision` as explicit types or use `generic`?
   - Recommendation: Add explicit provider types for better validation and UI support

## Sources

### Primary (HIGH confidence)
- [Claude Vision API Documentation](https://platform.claude.com/docs/en/build-with-claude/vision) - Image format, base64 encoding, limits, code examples
- [AWS.Textract Elixir Docs](https://hexdocs.pm/aws/AWS.Textract.html) - API functions, parameters
- [OpenAI Vision Guide](https://platform.openai.com/docs/guides/images-vision) - Vision API format, token costs

### Secondary (MEDIUM confidence)
- [tesseract_ocr hexdocs](https://hexdocs.pm/tesseract_ocr/readme.html) - Local OCR wrapper usage
- [pdf_extractor GitHub](https://github.com/nelsonmestevao/pdf_extractor) - Python bridge approach
- [pdf2image hex.pm](https://hex.pm/packages/pdf2image) - Ghostscript-based conversion
- [google_api_vision hex.pm](https://hex.pm/packages/google_api_vision) - Google Vision client

### Tertiary (LOW confidence)
- [Elixir Forum discussions](https://elixirforum.com/t/best-libraries-methods-for-parsing-text-and-content-pdf-files/63892) - Community recommendations for PDF parsing
- [OCR Benchmark 2026](https://research.aimultiple.com/ocr-accuracy/) - Comparative accuracy claims

## Metadata

**Confidence breakdown:**
- Standard stack: MEDIUM - Libraries verified on hex.pm but some have low adoption
- Architecture: HIGH - Based on existing project patterns and official API docs
- Pitfalls: MEDIUM - Based on general OCR knowledge and documented issues

**Research date:** 2026-01-23
**Valid until:** 2026-02-23 (30 days - stable domain)
