---
phase: 08-user-experience
plan: 03
name: Template Library
completed: 2026-01-23
duration: 2min
subsystem: workflows
tags: [templates, clone, liveview, ux]

dependency-graph:
  requires: ["08-01"]
  provides:
    - WorkflowTemplates module with 11 categorized templates
    - clone_workflow/3 function for template/workflow cloning
    - TemplateBrowserLive page with category filtering
  affects: ["08-04", "09"]

tech-stack:
  patterns:
    - Static template definitions as module attributes
    - LiveView with filtering and search
    - Transaction-based cloning with ID remapping

key-files:
  created:
    - lib/agentic/workflows/workflow_templates.ex
    - lib/agentic_web/live/template_browser_live.ex
  modified:
    - lib/agentic/workflows.ex
    - lib/agentic_web/router.ex

decisions:
  - key: template-storage
    choice: Static module attributes
    reason: Templates are curated, no need for database storage
  - key: clone-id-generation
    choice: Generate new UUIDs for all nodes and edges
    reason: Ensures no ID conflicts, clean separation from source
  - key: featured-templates
    choice: Mark 4 templates as featured
    reason: Guide users to most common use cases

metrics:
  tasks: 2
  commits: 2
  files-created: 2
  files-modified: 2
---

# Phase 08 Plan 03: Template Library Summary

Workflow template library with 11 pre-built templates across 5 categories and clone-to-new-workflow functionality.

## What Was Built

### Task 1: WorkflowTemplates Module
Created `lib/agentic/workflows/workflow_templates.ex` with:
- **5 categories:** Marketing, Sales, Support, Operations, AI Workflows
- **11 templates** with full node/edge definitions:
  - Marketing: Lead Capture to Email, AI Content Generator, Social Media Sentiment
  - Sales: AI Lead Qualifier, Follow-up Reminder
  - Support: Support Ticket Router, AI Auto-Reply
  - Operations: Data Sync Webhook, Error Alert Pipeline
  - AI: Document Processor, Multi-Model Analysis
- **4 featured templates** highlighted for common use cases
- Accessor functions: `all/0`, `featured/0`, `by_category/1`, `get/1`, `categories/0`

### Task 2: Clone Workflow and Template Browser
**clone_workflow/3 function** in `lib/agentic/workflows.ex`:
- Handles both template maps and Workflow structs
- Generates new UUIDs for workflow, all nodes, and all edges
- Remaps edge source/target references to new node IDs
- Supports attribute overrides (e.g., custom name)

**TemplateBrowserLive** at `/templates`:
- Grid display of all templates with category badges
- Featured templates section (shown when no filters applied)
- Category dropdown filter
- Text search (searches name and description)
- "Use Template" button creates workflow and redirects to builder

## Commits

| Hash | Description |
|------|-------------|
| 27160b2 | feat(08-03): create WorkflowTemplates module with 11 templates |
| 182ec5c | feat(08-03): add clone_workflow and TemplateBrowserLive |

## Verification Results

- `mix compile` succeeds with no new warnings
- WorkflowTemplates.all() returns 11 templates
- WorkflowTemplates.by_category(:marketing) returns 3 templates
- WorkflowTemplates.featured() returns 4 templates
- clone_workflow/2 and clone_workflow/3 functions exported
- /templates route accessible in authenticated scope

## Deviations from Plan

None - plan executed exactly as written.

## Technical Notes

### Template Structure
Each template contains:
```elixir
%{
  id: "unique_string_id",
  name: "Display Name",
  description: "User-facing description",
  category: :atom_category,
  featured: true,  # optional
  nodes: [%{id, type, name, position_x, position_y, config}],
  edges: [%{source_node_id, target_node_id, source_handle, target_handle}]
}
```

### Clone ID Remapping
The clone process:
1. Creates new workflow with merged attributes
2. Builds old_id -> new_uuid mapping for all nodes
3. Inserts nodes with new UUIDs
4. Inserts edges with remapped source/target node IDs

## Next Steps

- 08-04: Workflow Testing (test case creation, execution, trace viewing)
- Template previews with miniature node diagrams (future enhancement)
