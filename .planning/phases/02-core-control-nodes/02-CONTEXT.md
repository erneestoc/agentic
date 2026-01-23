# Phase 2: Core Control Nodes - Context

**Gathered:** 2026-01-23
**Status:** Ready for planning

<domain>
## Phase Boundary

Implement loop, switch, parse_json, and merge node processors. Users can build workflows with iteration, branching, data transformation, and parallel execution. This phase adds control flow primitives — no UI changes, no new integrations.

</domain>

<decisions>
## Implementation Decisions

### Loop Node Behavior
- Magic variables for iteration state: `{{loop.item}}` and `{{loop.index}}` injected into context automatically
- Sequential execution — one iteration completes before next starts
- Fail fast on error — abort remaining iterations when one fails, workflow can handle error
- Output is array of results — collect output from each iteration into an array

### Switch Node Matching
- Full expression support — operators like >, <, contains, regex, equality
- Default case is optional — not required, workflow can proceed without
- Configurable multi-match — user chooses per-switch whether first-match-only or all-matches execute
- No match behavior — continue workflow to next node after switch (no error, no branch executed)

### Parse JSON Path Syntax
- JSONPath syntax — full spec support ($.store.book[*].author)
- Missing paths return null — workflow can check/handle, not an error
- Single path per node — chain nodes for multiple extractions (simpler UX)
- Array output for multi-match — paths like $.users[*].name return array of all matches

### Merge Node Strategy
- Last wins on conflict — when parallel branches output same key, later branch overwrites
- Wait for all branches — collect all incoming branch outputs before proceeding
- Flat merge — shallow merge all branch outputs into one object
- Fail merge on branch error — if any branch fails, merge fails (workflow can handle)

### Claude's Discretion
- Exact JSONPath library to use (research available options in Elixir)
- Expression evaluator implementation for switch conditions
- How to track "later branch" ordering for merge conflicts
- Internal data structures for tracking loop state

</decisions>

<specifics>
## Specific Ideas

- Loop should feel like a foreach — iterate over array, expose current item
- Switch with expressions should allow things like: `{{status}} == "active"`, `{{count}} > 10`, `{{name}} contains "test"`
- JSONPath is more widely known than JMESPath — better for non-developer users who might look up examples
- Merge is the "join point" after parallel branches split from a switch or condition

</specifics>

<deferred>
## Deferred Ideas

None — discussion stayed within phase scope.

</deferred>

---

*Phase: 02-core-control-nodes*
*Context gathered: 2026-01-23*
