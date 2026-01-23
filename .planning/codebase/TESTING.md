# Testing Patterns

**Analysis Date:** 2026-01-22

## Test Framework

**Runner:**
- ExUnit (Elixir standard testing framework)
- Configured via `test_helper.exs` and `mix.exs`
- Version: Built-in to Elixir ~> 1.15 (specified in `mix.exs`)

**Assertion Library:**
- ExUnit assertions: `assert`, `refute`, `assert_raise`
- Changeset testing: `assert {:error, changeset}`, error pattern matching

**Run Commands:**
```bash
mix test                  # Run all tests
mix test --watch         # Watch mode (via phoenix_live_reload)
mix test test/path/file_test.exs  # Run specific test file
mix precommit            # Run tests as part of precommit task
```

**Configuration:**
- `test_helper.exs` configures ExUnit and database sandbox
- Sandbox mode: `:manual` for database transaction rollback per test
- Test alias: `mix test` = `ecto.create --quiet && ecto.migrate --quiet && test`

## Test File Organization

**Location:**
- Co-located with source in `test/` directory matching `lib/` structure
- Example: `lib/agentic/accounts.ex` tested by `test/agentic/accounts_test.exs`
- Web tests: `test/agentic_web/controllers/`, `test/agentic_web/` directories

**Naming:**
- Context tests: `{context}_test.exs` (e.g., `accounts_test.exs`)
- Controller tests: `{controller}_test.exs` (e.g., `page_controller_test.exs`)
- Module tests: `{module}_test.exs` (e.g., `user_auth_test.exs`)

**Structure:**
```
test/
├── agentic/                    # Core domain logic tests
│   └── accounts_test.exs
├── agentic_web/                # Web layer tests
│   ├── controllers/
│   │   └── page_controller_test.exs
│   └── user_auth_test.exs
├── support/                    # Test helpers and fixtures
│   ├── conn_case.ex            # ConnCase template for HTTP tests
│   ├── data_case.ex            # DataCase template for data layer tests
│   └── fixtures/
│       └── accounts_fixtures.ex
└── test_helper.exs             # Global test configuration
```

## Test Structure

**Suite Organization:**

```elixir
defmodule Agentic.AccountsTest do
  use Agentic.DataCase  # or AgenticWeb.ConnCase for HTTP tests

  alias Agentic.Accounts

  import Agentic.AccountsFixtures

  describe "get_user_by_email/1" do
    test "does not return the user if the email does not exist" do
      refute Accounts.get_user_by_email("unknown@example.com")
    end

    test "returns the user if the email exists" do
      %{id: id} = user = user_fixture()
      assert %User{id: ^id} = Accounts.get_user_by_email(user.email)
    end
  end
end
```

**Patterns:**
- `describe/2` blocks group related tests by functionality
  - Each `describe` tests one public function or feature
  - Tests within describe share setup context
- `test/3` blocks define individual test cases
  - Format: `test "description", %{context} do`
- `setup/1` blocks provide test context
  - Example: `setup do %{user: user_fixture()} end`
  - Context passed as second parameter to test
- `assert`, `refute` used for synchronous assertions

**Setup Patterns:**

```elixir
# Simple setup returning context
setup do
  %{user: user_fixture()}
end

# Setup with tagged context
setup %{conn: conn} do
  Agentic.DataCase.setup_sandbox(%{})
  {:ok, conn: Phoenix.ConnTest.build_conn()}
end

# Helper setup function (defined in ConnCase)
setup :register_and_log_in_user
```

## Mocking

**Framework:** Mox (not explicitly configured - minimal mocking used)

**Patterns:**
- Database sandbox isolation instead of mocking
- Fixture-based test data creation
- No explicit mock library configured in `mix.exs`
- Real database used with rollback via `Ecto.Adapters.SQL.Sandbox`

**What to Mock:**
- External API calls (would require Mox setup if needed)
- Not observed in examined tests - tests use fixtures instead

**What NOT to Mock:**
- Database queries (use Repo directly with sandbox isolation)
- Business logic functions (test actual implementation)
- Email sending (intercepted via Swoosh test adapter in test environment)

## Fixtures and Factories

**Test Data:**

Fixtures defined in `test/support/fixtures/accounts_fixtures.ex`:

```elixir
# Value generators
def unique_user_email, do: "user#{System.unique_integer()}@example.com"
def valid_user_password, do: "hello world!"

# Attribute builders
def valid_user_attributes(attrs \\ %{}) do
  Enum.into(attrs, %{
    email: unique_user_email()
  })
end

# Entity factories
def unconfirmed_user_fixture(attrs \\ %{}) do
  {:ok, user} =
    attrs
    |> valid_user_attributes()
    |> Accounts.register_user()
  user
end

def user_fixture(attrs \\ %{}) do
  user = unconfirmed_user_fixture(attrs)
  token = extract_user_token(fn url ->
    Accounts.deliver_login_instructions(user, url)
  end)
  {:ok, {user, _expired_tokens}} = Accounts.login_user_by_magic_link(token)
  user
end
```

**Location:**
- `test/support/fixtures/accounts_fixtures.ex` - centralized fixtures for domain entities
- Imported via `import Agentic.AccountsFixtures` in test modules
- Fixtures accept optional `attrs` parameter to override defaults

**Pattern:**
- Generators for unique/variable values: `unique_user_email/0`
- Attribute builders: `valid_user_attributes/1` combining defaults
- Factory functions: `user_fixture/1`, `unconfirmed_user_fixture/1`
- Helper extractors: `extract_user_token/1` for email-based tokens

## Coverage

**Requirements:** Not explicitly enforced
- No coverage threshold in `mix.exs`
- 8 test files covering critical paths

**View Coverage:**
```bash
mix test --cover  # Not configured with specific coverage tool
```

## Test Types

**Unit Tests:**
- Scope: Context functions and changesets
- Approach: Direct function calls with fixtures
- Examples: `Agentic.AccountsTest`, `test_helper.exs` setup
- Verify: Return values, error handling, state changes

**Integration Tests:**
- Scope: HTTP requests through controllers and live views
- Approach: ConnCase with simulated HTTP connections
- Examples: `PageControllerTest`, `UserAuthTest`
- Verify: Response codes, redirects, session state, authentication

**Shared Test Cases:**
- `Agentic.DataCase` - base case for data layer tests with database sandbox
  - Located: `test/support/data_case.ex`
  - Provides: `Repo` access, Ecto imports, error helpers
  - Setup: SQL sandbox auto-rollback per test

- `AgenticWeb.ConnCase` - base case for HTTP tests
  - Located: `test/support/conn_case.ex`
  - Provides: `@endpoint`, Phoenix.ConnTest imports, test helpers
  - Helpers: `register_and_log_in_user/1`, `log_in_user/2`, `log_in_user/3`

**E2E Tests:**
- Not observed in codebase
- No E2E framework configured (e.g., Hound, Wallaby)

## Common Patterns

**Async Testing:**

```elixir
use AgenticWeb.ConnCase, async: true
```

- Async enabled for stateless controller tests
- Disabled by default for DataCase (shared database resource)
- Can be enabled per-test with `:async` tag if safe

**Pattern Matching in Assertions:**

```elixir
# Extract and verify in single assertion
test "returns the user with the given id" do
  %{id: id} = user = user_fixture()
  assert %User{id: ^id} = Accounts.get_user!(user.id)
end

# Caret (^) pins variable for comparison
assert %User{id: ^id} = result
# Equivalent to: assert result.id == id
```

**Changeset Testing:**

```elixir
test "validates email when given" do
  {:error, changeset} = Accounts.register_user(%{email: "not valid"})
  assert %{email: ["must have the @ sign and no spaces"]} = errors_on(changeset)
end
```

- `errors_on/1` helper from `DataCase` transforms changeset errors to message map
- Pattern matches error structure directly

**HTTP Response Verification:**

```elixir
test "GET / shows landing page for unauthenticated users", %{conn: conn} do
  conn = get(conn, ~p"/")
  assert html_response(conn, 200) =~ "Build AI-Powered Workflows"
end

test "GET / redirects authenticated users to studio", %{conn: conn} do
  user = Agentic.AccountsFixtures.user_fixture()
  conn = conn |> log_in_user(user) |> get(~p"/")
  assert redirected_to(conn) == ~p"/studio"
end
```

- `get/2` executes HTTP GET request
- `html_response/2` extracts response body with status check
- `redirected_to/1` verifies redirect location
- `~p"/path"` sigil creates verified routes (type-safe)

**Session and Cookie Testing:**

```elixir
test "stores the user token in the session", %{conn: conn, user: user} do
  conn = UserAuth.log_in_user(conn, user)
  assert token = get_session(conn, :user_token)
  assert Accounts.get_user_by_session_token(token)
end

test "writes a cookie if remember_me is configured", %{conn: conn, user: user} do
  conn = conn |> fetch_cookies() |> UserAuth.log_in_user(user, %{"remember_me" => "true"})
  assert get_session(conn, :user_token) == conn.cookies[@remember_me_cookie]
  assert %{value: signed_token, max_age: max_age} = conn.resp_cookies[@remember_me_cookie]
end
```

- `get_session/2` retrieves session values
- `fetch_cookies/1` required before cookie assertions
- `get_session/2` checks session state
- `put_session/3` sets session values for test setup
- `conn.cookies` and `conn.resp_cookies` inspect cookie state

**Error Testing:**

```elixir
test "raises if id is invalid" do
  assert_raise Ecto.NoResultsError, fn ->
    Accounts.get_user!("11111111-1111-1111-1111-111111111111")
  end
end

test "returns user and (deleted) token for confirmed user" do
  # one time use only
  assert {:error, :not_found} = Accounts.login_user_by_magic_link(encoded_token)
end
```

- `assert_raise/2` verifies exception is raised
- Pattern match on `{:error, reason}` tuples
- Transaction rollback patterns: `{:error, :transaction_aborted}`

**Async/Await Testing:**

```elixir
# GenStateMachine state transitions
def handle_event({:call, from}, {:user_message, content, metadata}, :active, data) do
  {:ok, message} = save_message(data.conversation, Message.user(content, metadata))
  data = %{data | messages: data.messages ++ [message]}
  {:next_state, :processing, data, [{:reply, from, {:ok, message}}]}
end
```

- State machines reply via `{:reply, from, value}`
- Caller blocked until reply sent
- No explicit async/await syntax (implemented via GenServer calls)

**Fixture Composition:**

```elixir
setup do
  user = user_fixture()
  token = Accounts.generate_user_session_token(user)
  %{user: user, token: token}
end
```

- Setup returns map of named fixtures
- Each test receives fixtures in context parameter
- Multiple fixture methods called in sequence, results merged

---

*Testing analysis: 2026-01-22*
