# Phase 8: User Experience - Context

**Gathered:** 2026-01-23
**Status:** Ready for planning

<domain>
## Phase Boundary

Polish the workflow building experience with better node configuration UI, workflow templates, testing capabilities, and version history. Covers four areas: node config forms with templates and validation, browsable template library with 10+ templates, workflow testing with sample data, and version history with restore capability.

</domain>

<decisions>
## Implementation Decisions

### Node configuration UI
- Grouped sections layout: related fields in collapsible sections (Basic, Advanced, etc.)
- Pre-filled templates: offer common configs like "OpenAI GPT-4", "Slack notification"
- Real-time validation + summary: inline errors as user types, plus summary of all issues at bottom
- Variable picker dropdown: click button to browse available variables from prior nodes

### Template library
- Organization by category: Marketing, Sales, Support, Operations, etc.
- Visual workflow diagram previews: miniature view of the node layout
- Clone then edit: create copy as-is, user edits in normal workflow editor
- Curated featured templates: hand-picked featured templates at the top

### Workflow testing
- JSON editor for test input: raw JSON textarea for full control
- Step-by-step trace results: show output from each node in execution order
- User chooses execution mode: toggle between dry run (simulated) and real execution per test
- Save test cases: name and save input data sets per workflow for reuse

### Version history
- Timeline view: visual timeline showing when changes were made
- Clone workflow capability: allow cloning workflows (useful for future A/B testing)
- Auto + manual versioning: auto on publish, plus manual "Save version" option
- Ask on restore: prompt user to choose replace current vs create new version
- Side-by-side diff: show two versions side by side with differences highlighted

### Claude's Discretion
- Exact section names and groupings for node configs
- Category names for template library
- Timeline visual design
- Diff highlighting implementation

</decisions>

<specifics>
## Specific Ideas

- Variable picker should show variables from upstream nodes in the workflow
- Templates should have at least 10 options covering common use cases
- Dry run mode should simulate external calls without actually sending SMS/emails/Slack messages
- Version cloning prepares for A/B testing feature (not in this phase)

</specifics>

<deferred>
## Deferred Ideas

- A/B testing for workflows — mentioned as future feature, clone capability prepares for it
- Autocomplete on typing {{ for variables — user chose picker dropdown instead

</deferred>

---

*Phase: 08-user-experience*
*Context gathered: 2026-01-23*
