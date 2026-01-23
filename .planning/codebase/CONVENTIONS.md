# Coding Conventions

**Analysis Date:** 2026-01-22

## Naming Patterns

**Files:**
- Elixir modules use snake_case filenames matching module structure
  - Example: `lib/agentic/accounts.ex` contains `Agentic.Accounts` module
  - Schema files: `lib/agentic/accounts/user.ex` contains `Agentic.Accounts.User`
  - Test files: `test/agentic/accounts_test.exs` for testing `Agentic.Accounts` context

**Functions:**
- Public functions use snake_case
- Getter functions follow patterns: `get_<entity>`, `get_<entity>!`, `list_<entities>`
  - Examples: `get_user_by_email/1`, `get_user!/1`, `list_agents/1`
- Query-building functions: `get_<entity>_by_<attribute>/1`
  - Example: `get_user_by_email/1`, `get_organization_by_slug/1`
- Mutation functions: `create_<entity>`, `update_<entity>`, `delete_<entity>`, `enable_<entity>`, `disable_<entity>`
  - Examples: `create_agent/2`, `update_prompt/2`, `enable_tool/1`
- Private functions (defp) use snake_case prefixed with `_` or context-specific verbs
  - Examples: `validate_node_type/1`, `split_system_messages/1`, `build_request_body/4`
- Query modifier functions: `change_<entity>/2` for changeset creation
  - Example: `change_agent/2`, `change_prompt/2`
- Bang functions (`!` suffix) raise `Ecto.NoResultsError` on failure
  - Example: `get_user!/1`, `get_agent!`, `get_integration!`

**Variables:**
- snake_case for all variables, including atoms
- Type variables: `type`, `name`, `status` (lowercase, generic)
- Collection variables: plural names (`users`, `agents`, `integrations`)
- Single entity variables: singular names (`user`, `agent`, `changeset`)

**Types:**
- Module names (PascalCase): `User`, `Agent`, `Workflow`, `Organization`
- Type annotations: `:binary_id`, `:string`, `:float`, `:map`, `:boolean`
- Type shortcuts: `@model_providers ~w(openai_compatible anthropic)` for atom lists

**Constants:**
- Uppercase with underscores: `@base_url`, `@api_version`, `@idle_timeout`
- Within modules at top level

## Code Style

**Formatting:**
- `mix format` command enforces formatting standards
- Configured in `.formatter.exs` with dependencies on `:ecto`, `:ecto_sql`, `:phoenix`
- Phoenix LiveView HTML formatter enabled via plugin
- Consistent indentation with 2 spaces

**Linting:**
- `mix compile --warnings-as-errors` enforces strict compilation warnings
- Part of precommit tasks: `mix precommit`
- No external linter configured; relies on Elixir compiler warnings

**Module Structure:**
- Top-level `@moduledoc` documentation for all modules
- Public functions grouped by functionality (via comments like `## Database getters`)
- Private functions (defp) placed after public functions
- Type definitions (@type, @type_spec) near top of function definitions

## Import Organization

**Standard Order:**
1. `use` declarations (e.g., `use Ecto.Schema`)
2. `import` statements (e.g., `import Ecto.Changeset`)
3. `alias` statements (grouped by module hierarchy)
4. `require` statements for macros

**Example from `Agentic.Accounts`:**
```elixir
defmodule Agentic.Accounts do
  @moduledoc """..."""

  import Ecto.Query, warn: false
  alias Agentic.Repo
  alias Agentic.Accounts.{User, UserToken, UserNotifier, Organization}
```

**Aliases:**
- Full module paths in most cases
- Multi-alias syntax for related modules: `alias Module.{SubA, SubB}`
- `:warn: false` on `import Ecto.Query` to suppress shadowing warnings

**No explicit path aliases configured** - absolute module paths used throughout

## Error Handling

**Patterns:**
- Ecto queries return `{:ok, struct} | {:error, changeset}` from context functions
  - Example: `Accounts.register_user/1` returns `{:ok, %User{}} | {:error, %Ecto.Changeset{}}`
- Bang functions (`!` suffix) raise exceptions, return raw value on success
  - Example: `Repo.get!(User, id)` raises `Ecto.NoResultsError` if not found
- Context functions wrap operations in tuples: `{:ok, value}` or `{:error, reason}`
- Changeset operations use `Ecto.Changeset` for validation tracking
  - Validation chain: `cast/3` → `validate_required/2` → `validate_inclusion/2` → custom validators

**Example:**
```elixir
def create_agent(%Organization{} = org, attrs) do
  %Agent{organization_id: org.id}
  |> Agent.changeset(attrs)
  |> Repo.insert()
end
```

**Constraint Validation:**
- Foreign key constraints declared in changesets: `foreign_key_constraint(:organization_id)`
- Validation rules in changeset: `validate_required`, `validate_number`, `validate_inclusion`

## Logging

**Framework:** `require Logger` at module level (not imported)

**Patterns:**
- `Logger.error/1` for API errors and request failures
  - Example: `Logger.error("Anthropic API error: status=#{status} body=#{inspect(body)}")`
- Log level used: `:error` for failures, context attached via string interpolation
- No debug/info logging observed in examined code

**Example:**
```elixir
require Logger

case Req.post(url, json: body, headers: headers) do
  {:ok, %{status: 200, body: response_body}} ->
    parse_response(response_body)
  {:ok, %{status: status, body: body}} ->
    Logger.error("Anthropic API error: status=#{status} body=#{inspect(body)}")
    {:error, {:api_error, status, body}}
end
```

## Comments

**When to Comment:**
- Module documentation mandatory via `@moduledoc` - explains purpose and usage
- Function documentation via `@doc` - documents behavior, parameters, return values, and examples
- Examples provided in `@doc` strings using `iex>` format
- Inline comments for non-obvious logic only (rare in examined code)
- Section dividers as comments: `## Database getters`, `## Mutations`, `## Settings`

**JSDoc/TSDoc:**
- Not applicable; Elixir uses `@doc` for documentation
- `@doc` strings support markdown formatting
- Examples use `iex>` prompts for REPL-style documentation

**Example:**
```elixir
@doc """
Gets a user by email and password.

## Examples

    iex> get_user_by_email_and_password("foo@example.com", "correct_password")
    %User{}

    iex> get_user_by_email_and_password("foo@example.com", "invalid_password")
    nil
"""
def get_user_by_email_and_password(email, password) do
  # Implementation
end
```

## Function Design

**Size:** Small, focused functions (avg 5-15 lines)
- Single responsibility per function
- Pipe operator used to chain transformations
- Private helper functions for complex operations

**Parameters:**
- Guard clauses enforce type constraints: `when is_binary(email)`, `when is_struct(ts, DateTime)`
- Pattern matching in function heads to destructure: `%Organization{} = org`
- Default parameters with `\\` operator: `def change_agent(%Agent{} = agent, attrs \\ %{})`

**Return Values:**
- Tuple returns for operations: `{:ok, value}` or `{:error, reason}`
- Direct returns from lookups: `nil` or struct
- Bang functions (`!`) return struct directly or raise exception
- Pipe chains return final transformation result

**Example:**
```elixir
def update_agent(%Agent{} = agent, attrs) do
  agent
  |> Agent.changeset(attrs)
  |> Repo.update()
end
```

## Module Design

**Exports:**
- All public functions (`def`) are exported by default
- No `__all__` export control (not idiomatic in Elixir)
- Private helper functions use `defp` (cannot be called outside module)

**Barrel Files:**
- No explicit barrel files observed
- Contexts (`Agentic.Agents`, `Agentic.Accounts`) serve as entry points for feature domains
- Submodules included via `alias Agentic.Agents.{Agent, Prompt, Tool}`

**Organization Pattern:**
- Context modules (`lib/agentic/agents.ex`) act as public API for domain
- Schema modules (`lib/agentic/agents/agent.ex`) handle data structure and changesets
- Support modules (behaviour, adapters) in subdirectories
- All logic flows through context functions, not direct schema manipulation

---

*Convention analysis: 2026-01-22*
