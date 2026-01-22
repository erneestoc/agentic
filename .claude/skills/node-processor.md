# Skill: Create Node Processor

## When to Use
When the user asks to add a new workflow node type, implement execution logic for a node, or extend workflow capabilities.

## Instructions

### 1. Define Node Type in NodeTypes

**File:** `lib/agentic/workflows/node_types.ex`

Add your node type to the `@node_types` map:

```elixir
"my_custom_node" => %{
  label: "My Custom Node",
  description: "Does something useful in the workflow",
  category: :action,  # :trigger, :ai, :logic, :transform, :action
  inputs: ["input"],
  outputs: ["output", "error"],
  config_schema: %{
    some_field: %{
      type: :string,
      label: "Some Field",
      description: "Description of this field",
      default: "default_value"
    },
    another_field: %{
      type: :select,
      label: "Options",
      options: ["option1", "option2", "option3"],
      default: "option1"
    }
  },
  defaults: %{
    name: "My Custom Node"
  }
}
```

**Config Schema Types:**
- `:string` - Text input
- `:text` / `:textarea` - Multi-line text
- `:number` - Numeric input (supports `min`, `max`, `step`)
- `:select` - Dropdown (requires `options`)
- `:multiselect` - Multiple selection
- `:boolean` - Checkbox
- `:keyvalue` - Key-value pairs
- `:json` - JSON editor
- `:code` - Code editor (supports `language`)
- `:tags` - Tag input

### 2. Create Node Processor

**File:** `lib/agentic/executions/node_processors/my_custom_node.ex`

```elixir
defmodule Agentic.Executions.NodeProcessors.MyCustomNode do
  @moduledoc """
  Processes the my_custom_node node type.

  ## Configuration

  - `some_field` - Description of what this does
  - `another_field` - Another config option

  ## Input Context

  Receives the accumulated context from previous nodes.

  ## Output

  Returns a map that gets merged into the execution context.
  """

  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  require Logger

  @impl true
  def process(node, context, execution) do
    config = node.config

    # Extract config values (with defaults)
    some_field = Map.get(config, "some_field", "default")
    another_field = Map.get(config, "another_field", "option1")

    # Render templates in config values
    some_field = render_template(some_field, context)

    # Do the actual work
    case do_work(some_field, another_field, context) do
      {:ok, result} ->
        Logger.info("MyCustomNode completed: #{inspect(result)}")
        {:ok, %{"result" => result, "success" => true}}

      {:error, reason} ->
        Logger.error("MyCustomNode failed: #{inspect(reason)}")
        {:error, reason}
    end
  end

  defp do_work(field1, field2, context) do
    # Your implementation here
    {:ok, %{"processed" => true}}
  end

  # Template rendering helper (use double braces: {{variable}})
  defp render_template(template, context) when is_binary(template) do
    Regex.replace(~r/\{\{(\w+)\}\}/, template, fn _, key ->
      case Map.get(context, key) || Map.get(context, String.to_atom(key)) do
        nil -> "{{#{key}}}"
        value when is_binary(value) -> value
        value -> inspect(value)
      end
    end)
  end

  defp render_template(value, _context), do: value
end
```

### 3. Register Processor in NodeProcessors

**File:** `lib/agentic/executions/node_processors.ex`

Add a clause to `get_processor/1`:

```elixir
def get_processor("my_custom_node"), do: Agentic.Executions.NodeProcessors.MyCustomNode
```

### 4. Example Processors

**HTTP Request Node:**
```elixir
def process(node, context, _execution) do
  config = node.config
  method = Map.get(config, "method", "GET")
  url = render_template(Map.get(config, "url", ""), context)
  headers = Map.get(config, "headers", %{})
  body = render_template(Map.get(config, "body", ""), context)

  request = Req.new(method: String.downcase(method), url: url, headers: headers)

  request = if body != "" and method in ["POST", "PUT", "PATCH"] do
    Req.merge(request, json: Jason.decode!(body))
  else
    request
  end

  case Req.request(request) do
    {:ok, %{status: status, body: response_body}} when status in 200..299 ->
      {:ok, %{"status" => status, "response" => response_body}}

    {:ok, %{status: status, body: response_body}} ->
      {:error, "HTTP #{status}: #{inspect(response_body)}"}

    {:error, reason} ->
      {:error, "Request failed: #{inspect(reason)}"}
  end
end
```

**Condition Node:**
```elixir
def process(node, context, _execution) do
  config = node.config
  field = Map.get(config, "field", "")
  operator = Map.get(config, "operator", "==")
  value = Map.get(config, "value", "")

  actual_value = get_nested_value(context, field)
  compare_value = parse_value(value)

  result = case operator do
    "==" -> actual_value == compare_value
    "!=" -> actual_value != compare_value
    ">" -> to_number(actual_value) > to_number(compare_value)
    "<" -> to_number(actual_value) < to_number(compare_value)
    ">=" -> to_number(actual_value) >= to_number(compare_value)
    "<=" -> to_number(actual_value) <= to_number(compare_value)
    "contains" -> String.contains?(to_string(actual_value), to_string(compare_value))
    "empty" -> is_nil(actual_value) or actual_value == ""
    "not_empty" -> not (is_nil(actual_value) or actual_value == "")
    _ -> false
  end

  {:ok, %{"result" => result, "true" => result, "false" => not result}}
end
```

**Transform Data Node:**
```elixir
def process(node, context, _execution) do
  config = node.config
  mapping = Map.get(config, "mapping", %{})

  output = Enum.reduce(mapping, %{}, fn {output_key, input_path}, acc ->
    value = if String.starts_with?(input_path, "{{") do
      render_template(input_path, context)
    else
      get_nested_value(context, input_path)
    end

    Map.put(acc, output_key, value)
  end)

  {:ok, %{"output" => output}}
end
```

## Key Conventions

1. **Always implement the Behaviour** - `@behaviour Agentic.Executions.NodeProcessors.Behaviour`
2. **Return `{:ok, output}` or `{:error, reason}`** - Output gets merged into context
3. **Support template variables** - Use `{{variable}}` syntax in configs
4. **Handle missing config gracefully** - Use `Map.get/3` with defaults
5. **Log important events** - Use `Logger` for debugging
6. **Access nested values** - Implement `get_nested_value/2` for dot notation
7. **Parse values appropriately** - Handle string/number conversions

## Testing Node Processors

```elixir
# In IEx or a test
alias Agentic.Executions.NodeProcessors.MyCustomNode

node = %{config: %{"some_field" => "{{name}}"}}
context = %{"name" => "John", "score" => 75}
execution = %{id: "test"}

{:ok, result} = MyCustomNode.process(node, context, execution)
IO.inspect(result)
```
