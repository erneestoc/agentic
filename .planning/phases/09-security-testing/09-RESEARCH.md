# Phase 9: Security & Testing - Research

**Researched:** 2026-01-23
**Domain:** Elixir Testing, CI/CD, GenStateMachine Testing
**Confidence:** HIGH

## Summary

This phase focuses on comprehensive test coverage for critical execution paths in an Elixir/Phoenix application with workflow execution, conversation state machines, and external service integrations. The testing stack leverages Elixir's built-in ExUnit framework with established ecosystem libraries for mocking (Mox for behaviors, Bypass for HTTP), factories (ExMachina), and background job testing (Oban's built-in testing modes).

The codebase already has proper test infrastructure in place: Ecto Sandbox configuration, DataCase/ConnCase helpers, and AccountsFixtures. The key additions needed are: Mox mock definitions for external services (LLM providers, SMS, Slack), Bypass for HTTP endpoint testing, ExMachina factories for workflow/execution records, and GitHub Actions CI configuration.

**Primary recommendation:** Use Mox for mocking behaviours (LLM, integrations), Bypass for HTTP endpoint testing, ExMachina factories for test data, and leverage Oban's `:inline` testing mode with `perform_job/3` for worker tests.

## Standard Stack

The established libraries/tools for this domain:

### Core

| Library | Version | Purpose | Why Standard |
|---------|---------|---------|--------------|
| ExUnit | (built-in) | Test framework | Ships with Elixir, tightly integrated with Mix |
| Mox | ~> 1.2 | Behavior-based mocking | Concurrent mock support, explicit contracts, verified at compile time |
| Bypass | ~> 2.1 | HTTP server mocking | Real HTTP server simulation, tests actual HTTP layer |
| ExMachina | ~> 2.8 | Factory data generation | Standard Elixir factory library, Ecto integration |

### Supporting

| Library | Version | Purpose | When to Use |
|---------|---------|---------|-------------|
| Oban.Testing | (built-in) | Job testing | Already configured in project (`:inline` mode) |
| Dialyxir | ~> 1.4 | Static analysis | CI type checking, catches interface mismatches |
| Credo | ~> 1.7 | Code quality | Linting, consistent code style |
| Ecto.Adapters.SQL.Sandbox | (built-in) | Database isolation | Already configured, enables async tests |

### Alternatives Considered

| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| Mox | Hammox | Hammox adds typespec checking but requires stricter typespecs |
| Bypass | ExVCR | ExVCR records real requests but adds fixture maintenance burden |
| ExMachina | Manual fixtures | Factories are more maintainable for complex domain models |

**Installation:**
```elixir
# In mix.exs deps (only: :test)
{:mox, "~> 1.2", only: :test},
{:bypass, "~> 2.1", only: :test},
{:ex_machina, "~> 2.8", only: [:dev, :test]},
{:dialyxir, "~> 1.4", only: [:dev, :test], runtime: false},
{:credo, "~> 1.7", only: [:dev, :test], runtime: false}
```

## Architecture Patterns

### Recommended Test Structure

```
test/
├── test_helper.exs              # ExUnit start, Mox setup
├── support/
│   ├── data_case.ex            # (exists) Database test case
│   ├── conn_case.ex            # (exists) HTTP test case
│   ├── factory.ex              # ExMachina factory definitions
│   ├── mocks.ex                # Mox mock definitions
│   ├── test_helpers.ex         # Shared test utilities
│   └── fixtures/
│       ├── accounts_fixtures.ex # (exists)
│       ├── workflows_fixtures.ex
│       └── workflow_definitions/ # JSON workflow fixtures
│           ├── simple_linear.json
│           ├── branching.json
│           └── loop_with_merge.json
├── agentic/
│   ├── workflows/
│   │   └── executor_test.exs    # Integration tests
│   ├── executions/
│   │   ├── agent_loop_test.exs  # Unit + integration
│   │   └── token_tracker_test.exs # Unit tests
│   └── conversations/
│       └── conversation_server_test.exs # State machine tests
└── agentic_web/
    └── ...
```

### Pattern 1: Mox for External Service Mocking

**What:** Define behaviours for external services, mock them with Mox
**When to use:** LLM providers, SMS (Twilio), Slack, email services
**Example:**
```elixir
# Source: https://hexdocs.pm/mox/Mox.html

# In lib/agentic/llm/behaviour.ex (already exists)
defmodule Agentic.LLM.Behaviour do
  @callback chat(config :: map(), messages :: list(), options :: keyword()) ::
    {:ok, map()} | {:error, term()}
end

# In test/support/mocks.ex
Mox.defmock(Agentic.LLM.MockAdapter, for: Agentic.LLM.Behaviour)
Mox.defmock(Agentic.Integrations.SMS.MockAdapter, for: Agentic.Integrations.SMS.Behaviour)

# In test
setup :verify_on_exit!

test "agent loop handles LLM response" do
  expect(Agentic.LLM.MockAdapter, :chat, fn _config, _msgs, _opts ->
    {:ok, %{
      content: "Test response",
      tool_calls: [],
      usage: %{prompt_tokens: 100, completion_tokens: 50, total_tokens: 150}
    }}
  end)

  # Test code that uses the mock...
end
```

### Pattern 2: Bypass for HTTP Endpoint Testing

**What:** Spin up real HTTP server returning canned responses
**When to use:** Testing HTTP request node processor, webhook handling
**Example:**
```elixir
# Source: https://hexdocs.pm/bypass/Bypass.html

setup do
  bypass = Bypass.open()
  {:ok, bypass: bypass}
end

test "HTTP request node handles success", %{bypass: bypass} do
  Bypass.expect_once(bypass, "POST", "/api/data", fn conn ->
    Plug.Conn.resp(conn, 200, ~s({"result": "success"}))
  end)

  node = %{config: %{"url" => "http://localhost:#{bypass.port}/api/data", "method" => "POST"}}
  assert {:ok, %{response: %{"result" => "success"}}} = HTTPRequest.execute(node, %{})
end

test "HTTP request node handles timeout", %{bypass: bypass} do
  Bypass.down(bypass)

  node = %{config: %{"url" => "http://localhost:#{bypass.port}/api/data"}}
  assert {:error, _reason} = HTTPRequest.execute(node, %{})
end
```

### Pattern 3: GenStateMachine State Testing

**What:** Test state transitions directly using `:sys.get_state/1`
**When to use:** Conversation server state machine testing
**Example:**
```elixir
# Source: https://github.com/ericentin/gen_state_machine

test "conversation transitions from active to processing on user message" do
  {:ok, pid} = ConversationServer.start_link(conversation.id)

  # Initial state should be :active
  {state, _data} = :sys.get_state(pid)
  assert state == :active

  # Send message triggers processing
  ConversationServer.send_message(conversation.id, "Hello")

  # Allow async processing
  Process.sleep(10)

  {state, data} = :sys.get_state(pid)
  assert state in [:processing, :waiting_input]
  assert length(data.messages) > 0
end

test "idle timeout transitions to abandoned" do
  # Use short timeout for test
  {:ok, pid} = ConversationServer.start_link(conversation.id)

  # Send state timeout event directly
  :gen_statem.cast(pid, {:test_idle_timeout})

  # Verify process stopped or state changed
end
```

### Pattern 4: Oban Worker Testing

**What:** Test Oban workers using `perform_job/3` helper
**When to use:** WorkflowExecutor and other background job tests
**Example:**
```elixir
# Source: https://hexdocs.pm/oban/testing.html

use Oban.Testing, repo: Agentic.Repo

test "workflow executor completes successfully" do
  workflow = insert(:workflow)
  execution = insert(:workflow_execution, workflow: workflow, status: "pending")

  assert :ok = perform_job(Agentic.Workers.WorkflowExecutor, %{execution_id: execution.id})

  # Verify database state
  updated = Repo.get!(WorkflowExecution, execution.id)
  assert updated.status == "completed"
end

test "workflow executor handles failures" do
  execution = insert(:workflow_execution, workflow: nil)

  assert {:error, _} = perform_job(Agentic.Workers.WorkflowExecutor, %{execution_id: execution.id})
end
```

### Pattern 5: ExMachina Factory Pattern

**What:** Define factories with associations and sequences
**When to use:** Creating test data for workflows, nodes, executions
**Example:**
```elixir
# Source: https://hexdocs.pm/ex_machina/ExMachina.html

defmodule Agentic.Factory do
  use ExMachina.Ecto, repo: Agentic.Repo

  def organization_factory do
    %Agentic.Accounts.Organization{
      name: sequence(:org_name, &"Test Org #{&1}"),
      slug: sequence(:org_slug, &"test-org-#{&1}")
    }
  end

  def workflow_factory do
    %Agentic.Workflows.Workflow{
      name: sequence(:workflow_name, &"Test Workflow #{&1}"),
      organization: build(:organization),
      status: "active"
    }
  end

  def node_factory do
    %Agentic.Workflows.Node{
      name: "Test Node",
      type: "transform_data",
      workflow: build(:workflow),
      config: %{}
    }
  end

  def workflow_execution_factory do
    %Agentic.Executions.WorkflowExecution{
      workflow: build(:workflow),
      status: "pending",
      trigger_data: %{}
    }
  end
end
```

### Anti-Patterns to Avoid

- **Mocking Ecto/Repo:** Don't mock database operations. Use Ecto Sandbox for isolation instead. The database is under your control and core to the application.
- **Ad-hoc mocking:** Never use process dictionary or module attribute tricks for mocking. Always use Mox with explicit behaviours.
- **Sleeping in tests:** Don't use `Process.sleep/1` to wait for async operations. Use `assert_eventually` or `Ecto.Adapters.SQL.Sandbox.allow/3` for process coordination.
- **Shared mutable state:** Each test should set up its own mocks. Don't rely on global stub state that persists across tests.
- **Testing implementation details:** Test public interfaces and outcomes, not internal function calls or private state.

## Don't Hand-Roll

Problems that look simple but have existing solutions:

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| HTTP mocking | Custom Plug or mock module | Bypass | Handles port binding, concurrent tests, connection lifecycle |
| Behavior mocking | Module attributes/ETS | Mox | Concurrent test support, compile-time verification |
| Test data generation | Inline maps/structs | ExMachina | Associations, sequences, maintainable factories |
| Background job testing | Manual GenServer calls | Oban.Testing | Proper job serialization, argument conversion |
| Async DB isolation | Manual sandbox management | Ecto.Adapters.SQL.Sandbox | Built-in support for async: true |

**Key insight:** Elixir's concurrency model makes testing infrastructure tricky. The ecosystem libraries handle process isolation, sandbox coordination, and mock ownership correctly. Hand-rolled solutions almost always have subtle concurrency bugs.

## Common Pitfalls

### Pitfall 1: Ecto Sandbox Ownership Errors

**What goes wrong:** `DBConnection.OwnershipError` in async tests when spawned processes access the database.
**Why it happens:** Spawned processes don't inherit sandbox ownership from the test process.
**How to avoid:** Use `Ecto.Adapters.SQL.Sandbox.allow/3` to grant access, or use `shared: true` mode (disables async).
**Warning signs:** Intermittent test failures, errors mentioning "ownership" or "checked out connection".

```elixir
# Correct pattern
setup tags do
  pid = Ecto.Adapters.SQL.Sandbox.start_owner!(Agentic.Repo, shared: not tags[:async])
  on_exit(fn -> Ecto.Adapters.SQL.Sandbox.stop_owner(pid) end)
  :ok
end
```

### Pitfall 2: Mox Global Mode with Async Tests

**What goes wrong:** Tests interfere with each other's mock expectations.
**Why it happens:** Global mode allows any process to consume expectations, breaking isolation.
**How to avoid:** Use private mode (default) with `allow/3`, or use `set_mox_from_context/1`.
**Warning signs:** "Expected exactly 1 call but got 0" errors that pass individually.

```elixir
# In test_helper.exs
Mox.defmock(...)

# In test module
setup :set_mox_from_context
setup :verify_on_exit!
```

### Pitfall 3: Bypass Port Conflicts

**What goes wrong:** `{:error, :eaddrinuse}` when multiple tests open Bypass.
**Why it happens:** Fixed port assignments conflict, or Bypass.open in setup_all.
**How to avoid:** Never use `Bypass.open/1` with fixed port. Always use dynamic `Bypass.open/0`.
**Warning signs:** Flaky failures on CI, "address already in use" errors.

### Pitfall 4: Oban Inline Mode Side Effects

**What goes wrong:** Jobs execute synchronously, affecting test assertions.
**Why it happens:** `:inline` mode runs jobs immediately in the calling process.
**How to avoid:** Use `with_testing_mode(:manual, fn -> ... end)` when you need to assert on enqueued jobs.
**Warning signs:** Can't use `assert_enqueued`, jobs complete before you can inspect them.

### Pitfall 5: GenStateMachine Test Timing

**What goes wrong:** State assertions fail because state changed asynchronously.
**Why it happens:** GenStateMachine processes events asynchronously.
**How to avoid:** Use synchronous calls (`:call` events) or `:sys.get_state/1` with brief waits.
**Warning signs:** Tests pass locally but fail on CI, timing-dependent failures.

### Pitfall 6: Non-Deterministic LLM Mock Responses

**What goes wrong:** Tests are flaky because mock responses don't match expected format.
**Why it happens:** LLM response structure varies; mocks must match exact expected format.
**How to avoid:** Create well-defined response fixtures that match `Agentic.LLM.Behaviour` return types exactly.
**Warning signs:** Pattern match failures on mock responses, inconsistent test results.

## Code Examples

Verified patterns from official sources:

### Mox Setup and Usage

```elixir
# test/support/mocks.ex
# Source: https://hexdocs.pm/mox/Mox.html

Mox.defmock(Agentic.LLM.MockAdapter, for: Agentic.LLM.Behaviour)
Mox.defmock(Agentic.Integrations.SMS.MockAdapter, for: Agentic.Integrations.SMS.Behaviour)
Mox.defmock(Agentic.Integrations.Slack.MockAdapter, for: Agentic.Integrations.Slack.Behaviour)

# test/test_helper.exs
ExUnit.start()
Ecto.Adapters.SQL.Sandbox.mode(Agentic.Repo, :manual)

# Import mocks
Code.require_file("support/mocks.exs", __DIR__)

# test/agentic/executions/agent_loop_test.exs
defmodule Agentic.Executions.AgentLoopTest do
  use Agentic.DataCase, async: true

  import Mox

  setup :verify_on_exit!

  describe "run/3" do
    test "completes when LLM returns final response without tool calls" do
      agent = build_agent()

      expect(Agentic.LLM.MockAdapter, :chat, fn _config, _msgs, _opts ->
        {:ok, %{
          content: "Final answer",
          tool_calls: nil,
          model: "test-model",
          usage: %{prompt_tokens: 50, completion_tokens: 20, total_tokens: 70}
        }}
      end)

      assert {:ok, result} = AgentLoop.run(agent, [%{role: "user", content: "Hello"}])
      assert result.response == "Final answer"
      assert result.stop_reason == :complete
      assert result.iterations == 1
    end

    test "stops at max iterations" do
      agent = build_agent()

      # Return tool calls to keep loop going
      expect(Agentic.LLM.MockAdapter, :chat, 3, fn _config, _msgs, _opts ->
        {:ok, %{
          content: nil,
          tool_calls: [%{"id" => "call_1", "function" => %{"name" => "test", "arguments" => "{}"}}],
          usage: %{prompt_tokens: 50, completion_tokens: 20, total_tokens: 70}
        }}
      end)

      assert {:ok, result} = AgentLoop.run(agent, [%{role: "user", content: "Loop"}], max_iterations: 3)
      assert result.stop_reason == :max_iterations
    end
  end
end
```

### Bypass HTTP Testing

```elixir
# test/agentic/executions/node_processors/http_request_test.exs
# Source: https://hexdocs.pm/bypass/Bypass.html

defmodule Agentic.Executions.NodeProcessors.HTTPRequestTest do
  use Agentic.DataCase, async: true

  alias Agentic.Executions.NodeProcessors.HTTPRequest

  setup do
    bypass = Bypass.open()
    {:ok, bypass: bypass}
  end

  describe "execute/2" do
    test "returns success for 2xx responses", %{bypass: bypass} do
      Bypass.expect_once(bypass, "GET", "/api/data", fn conn ->
        Plug.Conn.resp(conn, 200, ~s({"status": "ok"}))
      end)

      node = %{config: %{"url" => endpoint_url(bypass, "/api/data"), "method" => "GET"}}

      assert {:ok, %{response: %{"status" => "ok"}, status: 200}} = HTTPRequest.execute(node, %{})
    end

    test "returns error for 4xx responses", %{bypass: bypass} do
      Bypass.expect_once(bypass, "GET", "/api/error", fn conn ->
        Plug.Conn.resp(conn, 404, ~s({"error": "not found"}))
      end)

      node = %{config: %{"url" => endpoint_url(bypass, "/api/error"), "method" => "GET"}}

      assert {:error, %{status: 404}} = HTTPRequest.execute(node, %{})
    end

    test "returns error when server is down", %{bypass: bypass} do
      Bypass.down(bypass)

      node = %{config: %{"url" => endpoint_url(bypass, "/api/data"), "method" => "GET"}}

      assert {:error, _reason} = HTTPRequest.execute(node, %{})
    end

    test "renders templates in URL", %{bypass: bypass} do
      Bypass.expect_once(bypass, "GET", "/users/123", fn conn ->
        Plug.Conn.resp(conn, 200, ~s({"id": 123}))
      end)

      node = %{config: %{"url" => endpoint_url(bypass, "/users/{{user_id}}"), "method" => "GET"}}
      context = %{"user_id" => "123"}

      assert {:ok, _} = HTTPRequest.execute(node, context)
    end
  end

  defp endpoint_url(bypass, path) do
    "http://localhost:#{bypass.port}#{path}"
  end
end
```

### GenStateMachine State Testing

```elixir
# test/agentic/conversations/conversation_server_test.exs
# Source: https://hexdocs.pm/gen_state_machine/GenStateMachine.html

defmodule Agentic.Conversations.ConversationServerTest do
  use Agentic.DataCase, async: false  # State machine tests need careful isolation

  import Mox

  alias Agentic.Conversations.ConversationServer

  setup :verify_on_exit!

  setup do
    # Create conversation with agent
    conversation = insert(:conversation, :with_agent)
    {:ok, conversation: conversation}
  end

  describe "state transitions" do
    test "starts in :active state", %{conversation: conversation} do
      {:ok, pid} = ConversationServer.start_link(conversation.id)

      {state, _data} = :sys.get_state(pid)
      assert state == :active

      GenStateMachine.stop(pid)
    end

    test "transitions to :processing on user message", %{conversation: conversation} do
      # Mock LLM to return immediately
      stub_llm_response()

      {:ok, pid} = ConversationServer.start_link(conversation.id)

      # Send message (synchronous call)
      {:ok, _message} = ConversationServer.send_message(conversation.id, "Hello")

      # After processing completes, should be in waiting_input
      # Give brief time for async processing
      :timer.sleep(50)

      {state, data} = :sys.get_state(pid)
      assert state in [:processing, :waiting_input]
      assert length(data.messages) >= 1

      GenStateMachine.stop(pid)
    end

    test "rejects messages in invalid states", %{conversation: conversation} do
      {:ok, pid} = ConversationServer.start_link(conversation.id)

      # Force into completed state
      GenStateMachine.cast(pid, {:end_conversation, "test"})
      :timer.sleep(10)

      # Server should have stopped
      refute Process.alive?(pid)
    end
  end

  defp stub_llm_response do
    stub(Agentic.LLM.MockAdapter, :chat, fn _config, _msgs, _opts ->
      {:ok, %{
        content: "Test response",
        tool_calls: nil,
        model: "test",
        usage: %{prompt_tokens: 10, completion_tokens: 5, total_tokens: 15}
      }}
    end)
  end
end
```

### ExMachina Factory Definitions

```elixir
# test/support/factory.ex
# Source: https://hexdocs.pm/ex_machina/ExMachina.html

defmodule Agentic.Factory do
  use ExMachina.Ecto, repo: Agentic.Repo

  alias Agentic.Accounts.{Organization, User}
  alias Agentic.Workflows.{Workflow, Node, Edge}
  alias Agentic.Executions.{WorkflowExecution, NodeExecution}
  alias Agentic.Agents.Agent
  alias Agentic.Conversations.Conversation

  def organization_factory do
    %Organization{
      name: sequence(:org_name, &"Test Org #{&1}"),
      slug: sequence(:org_slug, &"test-org-#{&1}")
    }
  end

  def user_factory do
    %User{
      email: sequence(:email, &"user#{&1}@example.com"),
      organization: build(:organization)
    }
  end

  def workflow_factory do
    %Workflow{
      name: sequence(:workflow_name, &"Test Workflow #{&1}"),
      organization: build(:organization),
      status: "active",
      nodes: [],
      edges: []
    }
  end

  def node_factory do
    %Node{
      id: Ecto.UUID.generate(),
      name: sequence(:node_name, &"Node #{&1}"),
      type: "transform_data",
      config: %{},
      position_x: 0,
      position_y: 0
    }
  end

  def edge_factory do
    %Edge{
      id: Ecto.UUID.generate(),
      source_node_id: nil,  # Set explicitly
      target_node_id: nil,  # Set explicitly
      condition: nil
    }
  end

  def workflow_execution_factory do
    workflow = build(:workflow)

    %WorkflowExecution{
      workflow: workflow,
      workflow_id: workflow.id,
      status: "pending",
      trigger_data: %{}
    }
  end

  def agent_factory do
    %Agent{
      name: sequence(:agent_name, &"Test Agent #{&1}"),
      organization: build(:organization),
      model_provider: "openai_compatible",
      model_name: "gpt-4",
      temperature: 0.7,
      system_prompt: "You are a helpful assistant."
    }
  end

  def conversation_factory do
    %Conversation{
      title: sequence(:conv_title, &"Conversation #{&1}"),
      organization: build(:organization),
      status: "active"
    }
  end

  # Trait-like functions
  def with_agent(conversation) do
    %{conversation | agent: build(:agent)}
  end

  def with_nodes(workflow, nodes) when is_list(nodes) do
    %{workflow | nodes: nodes}
  end
end
```

### GitHub Actions CI Workflow

```yaml
# .github/workflows/ci.yml
# Source: https://fly.io/phoenix-files/github-actions-for-elixir-ci/

name: CI

on:
  push:
    branches: [main]
  pull_request:
    branches: [main]

env:
  MIX_ENV: test
  ELIXIR_VERSION: '1.16.0'
  OTP_VERSION: '26.2'

jobs:
  test:
    name: Test
    runs-on: ubuntu-latest

    services:
      postgres:
        image: postgres:16-alpine
        env:
          POSTGRES_USER: postgres
          POSTGRES_PASSWORD: postgres
          POSTGRES_DB: agentic_test
        options: >-
          --health-cmd pg_isready
          --health-interval 10s
          --health-timeout 5s
          --health-retries 5
        ports:
          - 5432:5432

    steps:
      - uses: actions/checkout@v4

      - name: Set up Elixir
        uses: erlef/setup-beam@v1
        with:
          elixir-version: ${{ env.ELIXIR_VERSION }}
          otp-version: ${{ env.OTP_VERSION }}

      - name: Cache deps
        uses: actions/cache@v4
        with:
          path: deps
          key: ${{ runner.os }}-mix-deps-${{ hashFiles('**/mix.lock') }}
          restore-keys: |
            ${{ runner.os }}-mix-deps-

      - name: Cache _build
        uses: actions/cache@v4
        with:
          path: _build
          key: ${{ runner.os }}-mix-build-${{ env.MIX_ENV }}-${{ hashFiles('**/mix.lock') }}
          restore-keys: |
            ${{ runner.os }}-mix-build-${{ env.MIX_ENV }}-
            ${{ runner.os }}-mix-build-

      - name: Install dependencies
        run: mix deps.get

      - name: Check formatting
        run: mix format --check-formatted

      - name: Compile (warnings as errors)
        run: mix compile --warnings-as-errors

      - name: Run Credo
        run: mix credo --strict

      - name: Run tests
        run: mix test

  dialyzer:
    name: Dialyzer
    runs-on: ubuntu-latest

    steps:
      - uses: actions/checkout@v4

      - name: Set up Elixir
        id: beam
        uses: erlef/setup-beam@v1
        with:
          elixir-version: ${{ env.ELIXIR_VERSION }}
          otp-version: ${{ env.OTP_VERSION }}

      - name: Cache deps
        uses: actions/cache@v4
        with:
          path: deps
          key: ${{ runner.os }}-mix-deps-${{ hashFiles('**/mix.lock') }}
          restore-keys: |
            ${{ runner.os }}-mix-deps-

      - name: Cache PLT
        uses: actions/cache@v4
        with:
          path: priv/plts
          key: ${{ runner.os }}-${{ steps.beam.outputs.elixir-version }}-${{ steps.beam.outputs.otp-version }}-plt
          restore-keys: |
            ${{ runner.os }}-${{ steps.beam.outputs.elixir-version }}-${{ steps.beam.outputs.otp-version }}-plt

      - name: Install dependencies
        run: mix deps.get

      - name: Create PLT directory
        run: mkdir -p priv/plts

      - name: Run Dialyzer
        run: mix dialyzer
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| setup-elixir action | erlef/setup-beam | 2022 | Official action deprecated, use ERLEF maintained version |
| Mock module with ETS | Mox behaviours | 2017+ | Concurrent test safety, explicit contracts |
| plt_file config | plt_local_path | Dialyxir 1.x | plt_file deprecated, use path-based config |
| Manual Oban testing | Oban.Testing module | Oban 2.0+ | Built-in testing helpers with mode switching |

**Deprecated/outdated:**
- `actions/setup-elixir`: Unmaintained, use `erlef/setup-beam` instead
- Dialyxir `plt_file` option: Use `plt_local_path` and `plt_core_path` instead
- Mock library (`jjh42/mock`): Use Mox for behavior-based mocking with concurrent test support

## Open Questions

Things that couldn't be fully resolved:

1. **LLM Behaviour Injection Pattern**
   - What we know: The LLM module directly calls adapters; there's no injection point
   - What's unclear: Best approach to inject mock without changing production code
   - Recommendation: Add config-based adapter selection: `Application.get_env(:agentic, :llm_adapter, Agentic.LLM)` and use that in tests

2. **Conversation Server Registry Testing**
   - What we know: ConversationServer uses Registry via_tuple naming
   - What's unclear: How to handle Registry in async tests
   - Recommendation: Use `async: false` for conversation server tests, or use unique registry names per test

## Sources

### Primary (HIGH confidence)
- [Mox v1.2.0 HexDocs](https://hexdocs.pm/mox/Mox.html) - Setup, expect/stub patterns, verification
- [Bypass v2.1.0 HexDocs](https://hexdocs.pm/bypass/Bypass.html) - HTTP mocking setup, error simulation
- [ExMachina v2.8.0 HexDocs](https://hexdocs.pm/ex_machina/ExMachina.html) - Factory patterns
- [Oban Testing Guide](https://hexdocs.pm/oban/testing.html) - Testing modes, perform_job
- [Dialyxir HexDocs](https://hexdocs.pm/dialyxir/Mix.Tasks.Dialyzer.html) - PLT caching config
- [GenStateMachine v3.0 HexDocs](https://hexdocs.pm/gen_state_machine/GenStateMachine.html) - State machine testing
- [erlef/setup-beam GitHub](https://github.com/erlef/setup-beam) - CI action documentation

### Secondary (MEDIUM confidence)
- [Fly.io Phoenix Files - GitHub Actions](https://fly.io/phoenix-files/github-actions-for-elixir-ci/) - CI workflow patterns
- [Ecto SQL Sandbox HexDocs](https://hexdocs.pm/ecto_sql/Ecto.Adapters.SQL.Sandbox.html) - Sandbox configuration

### Tertiary (LOW confidence)
- Various ElixirForum discussions on state machine testing patterns

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH - All libraries verified via HexDocs, widely adopted
- Architecture: HIGH - Patterns from official documentation and established practices
- Pitfalls: HIGH - Common issues documented in official guides and community resources

**Research date:** 2026-01-23
**Valid until:** 2026-03-23 (60 days - testing patterns are stable)
