---
phase: 10
plan: 03
subsystem: knowledge
tags: [chunking, text-processing, rag, embeddings]

dependency_graph:
  requires: []
  provides:
    - "Recursive character text chunker"
    - "Token estimation heuristic"
    - "Overlap-based context preservation"
  affects:
    - "10-04: Document processor worker (uses Chunker.chunk)"
    - "Knowledge search (retrieves chunks)"

tech_stack:
  added: []
  patterns:
    - "Recursive separator hierarchy for text splitting"
    - "Chunk merging to avoid fragmentation"
    - "Overlap injection between consecutive chunks"

key_files:
  created:
    - lib/agentic/knowledge/chunker.ex
    - test/agentic/knowledge/chunker_test.exs
  modified: []

decisions:
  - decision: "4 chars per token heuristic"
    rationale: "Reasonable approximation for English without tokenizer dependency"
    alternatives: ["tiktoken library", "model-specific tokenizer"]
  - decision: "Separator hierarchy: paragraph > line > sentence > word > char"
    rationale: "Preserves semantic boundaries at largest possible unit"
    alternatives: ["Fixed-size splitting", "Semantic chunking with embeddings"]
  - decision: "Overlap added to chunk start, not end"
    rationale: "Cleaner implementation, same context preservation effect"
    alternatives: ["Overlap at chunk end", "Bidirectional overlap"]

metrics:
  duration: "~3 min"
  completed: "2026-01-25"
---

# Phase 10 Plan 03: Recursive Character Text Chunker Summary

**One-liner:** Recursive text chunker with paragraph/sentence/word hierarchy, 10% overlap, and ~4 chars/token estimation.

## What Was Built

The `Agentic.Knowledge.Chunker` module implements a recursive character text splitting algorithm optimized for RAG (Retrieval-Augmented Generation) workloads.

### Core Algorithm

1. **Hierarchical splitting** - Tries separators in order of semantic importance:
   - `"\n\n"` (paragraph breaks) - most preferred
   - `"\n"` (line breaks)
   - `". "` (sentence boundaries)
   - `" "` (word boundaries)
   - `""` (character-level) - last resort

2. **Small chunk merging** - Adjacent undersized chunks are combined to avoid fragmentation and improve embedding quality.

3. **Overlap injection** - Each chunk after the first includes content from the previous chunk's end, preserving context at boundaries.

### API

```elixir
# Basic usage - returns list of {content, index} tuples
Chunker.chunk(text)
# => [{"First chunk content", 0}, {"Second chunk content", 1}]

# With options
Chunker.chunk(text, chunk_size: 256, overlap: 25)

# Token estimation helper
Chunker.estimate_tokens("hello world")
# => 2
```

### Options

| Option | Default | Description |
|--------|---------|-------------|
| `:chunk_size` | 512 | Target size in tokens |
| `:overlap` | 51 | Overlap tokens (~10% of default chunk_size) |

## Test Coverage

22 tests covering:
- Empty/whitespace handling
- Single chunk for short text
- Paragraph boundary splitting
- Sentence boundary splitting
- Word boundary splitting
- Overlap between consecutive chunks
- Sequential indices (0, 1, 2...)
- Custom chunk_size and overlap options
- Unicode/grapheme handling
- Edge cases (single char, long single word)

## Commits

| Hash | Type | Description |
|------|------|-------------|
| `4e0fdd7` | test | Add failing tests for Chunker module |
| `671f2ab` | feat | Implement recursive text chunker |
| `cc3b402` | refactor | Simplify add_indices function |

## Deviations from Plan

None - plan executed exactly as written.

## Verification Results

1. **All tests pass** - 22/22
2. **Real text chunking** - Produces `{content, index}` tuples as specified
3. **Overlap verified** - Second chunk starts with "it reasonable." from first chunk end
4. **Long documents** - 50 paragraphs produces 4 properly indexed chunks

## Integration Points

### Upstream (called by)
- `Agentic.Workers.DocumentProcessor` - Will call `Chunker.chunk/2` after text extraction

### Downstream (depends on)
- None - standalone module with no external dependencies

## Next Phase Readiness

Ready for 10-04 (Document Processor Worker):
- Chunker API is complete and tested
- Returns indexed tuples ready for `KnowledgeChunk` insertion
- No blockers identified
