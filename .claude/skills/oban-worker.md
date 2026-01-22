# Skill: Create Oban Worker

## When to Use
When the user asks to create a background job, scheduled task, async processing, or any work that should happen outside the request/response cycle.

## Instructions

### 1. Add Oban to the Project (if not already added)

In `mix.exs`:
```elixir
defp deps do
  [
    {:oban, "~> 2.17"}
  ]
end
```

In `config/config.exs`:
```elixir
config :agentic, Oban,
  repo: Agentic.Repo,
  plugins: [
    Oban.Plugins.Pruner,
    {Oban.Plugins.Cron, crontab: [
      # {"*/5 * * * *", Agentic.Workers.SomeScheduledWorker}
    ]}
  ],
  queues: [
    default: 10,
    email_polling: 5,
    workflow_execution: 20,
    llm_calls: 10,
    notifications: 5
  ]
```

In `lib/agentic/application.ex`:
```elixir
children = [
  # ... other children
  {Oban, Application.fetch_env!(:agentic, Oban)}
]
```

Run migration:
```bash
mix ecto.gen.migration add_oban_jobs_table
```

Then in the migration:
```elixir
defmodule Agentic.Repo.Migrations.AddObanJobsTable do
  use Ecto.Migration

  def up, do: Oban.Migration.up(version: 12)
  def down, do: Oban.Migration.down(version: 1)
end
```

### 2. Create Worker Module

Location: `lib/agentic/workers/<worker_name>.ex`

```elixir
defmodule Agentic.Workers.ProcessSomething do
  @moduledoc """
  Processes [describe what this worker does].

  ## Usage

      %{item_id: "uuid"}
      |> Agentic.Workers.ProcessSomething.new()
      |> Oban.insert()

  ## Options

  - `priority` - Job priority (0-3, lower is higher priority)
  - `scheduled_at` - When to run the job
  - `max_attempts` - Override default max attempts
  """

  use Oban.Worker,
    queue: :default,
    max_attempts: 3,
    unique: [period: 60]  # Prevent duplicates within 60 seconds

  alias Agentic.SomeContext

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"item_id" => item_id}, attempt: attempt}) do
    item = SomeContext.get_item!(item_id)

    case process_item(item) do
      {:ok, result} ->
        # Optionally broadcast result
        Agentic.PubSub.broadcast("item:#{item_id}", :processed, result)
        :ok

      {:error, :retryable_error} when attempt < 3 ->
        # Return error to trigger retry
        {:error, "Retryable error, will retry"}

      {:error, :permanent_error} ->
        # Cancel retries by returning :discard
        {:discard, "Permanent error, not retrying"}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp process_item(item) do
    # Your processing logic here
    {:ok, item}
  end
end
```

### 3. Enqueue Jobs

```elixir
# Simple enqueue
%{item_id: item.id}
|> Agentic.Workers.ProcessSomething.new()
|> Oban.insert()

# With options
%{item_id: item.id}
|> Agentic.Workers.ProcessSomething.new(
  priority: 1,
  scheduled_at: DateTime.add(DateTime.utc_now(), 60, :second)
)
|> Oban.insert()

# Multiple jobs in a transaction
Ecto.Multi.new()
|> Oban.insert(:job1, Agentic.Workers.Job1.new(%{id: 1}))
|> Oban.insert(:job2, Agentic.Workers.Job2.new(%{id: 2}))
|> Agentic.Repo.transaction()
```

### 4. Scheduled/Cron Workers

For workers that run on a schedule, add to config:

```elixir
{Oban.Plugins.Cron, crontab: [
  {"0 * * * *", Agentic.Workers.HourlyCleanup},           # Every hour
  {"*/5 * * * *", Agentic.Workers.CheckAbandonedConvos},  # Every 5 minutes
  {"0 0 * * *", Agentic.Workers.DailyReport}              # Daily at midnight
]}
```

The worker doesn't need special args - it receives empty args:

```elixir
defmodule Agentic.Workers.HourlyCleanup do
  use Oban.Worker, queue: :default

  @impl Oban.Worker
  def perform(%Oban.Job{}) do
    # Cleanup logic
    :ok
  end
end
```

## Key Conventions

1. **Always return** `:ok`, `{:ok, result}`, `{:error, reason}`, or `{:discard, reason}`
2. **Use unique constraints** to prevent duplicate jobs
3. **Set appropriate max_attempts** based on idempotency
4. **Use separate queues** for different job types
5. **Log important events** for debugging
6. **Make jobs idempotent** - they may run multiple times
7. **Keep args serializable** - only JSON-compatible data
8. **Use Ecto.Multi** for jobs that need transactional guarantees
