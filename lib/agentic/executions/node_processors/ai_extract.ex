defmodule Agentic.Executions.NodeProcessors.AIExtract do
  @moduledoc """
  Processor for AI Extract nodes.

  Extracts structured data from unstructured text using LLM.
  Validates output against user-provided schema and performs type coercion.
  """

  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  require Logger

  alias Agentic.Credentials
  alias Agentic.LLM
  alias Agentic.Executions.LLMUtils

  @default_model "gpt-4o-mini"
  @default_temperature 0.1
  @default_max_tokens 2048

  @impl true
  def execute(node, context) do
    config = node.config

    fields = get_config(config, "fields", "{}")
    instructions = get_config(config, "instructions", nil)
    credential_id = get_config(config, "credential_id", nil)
    model = get_config(config, "model", @default_model)
    max_tokens = get_config(config, "max_tokens", @default_max_tokens)
    adapter = get_config(config, "llm_adapter", nil)

    input_text = get_input_text(context, config)

    with {:ok, schema} <- parse_fields(fields),
         {:ok, json_schema} <- normalize_schema(schema),
         {:ok, llm_config} <- build_llm_config(credential_id, model) do
      messages = build_extract_messages(input_text, json_schema, instructions)

      result =
        LLMUtils.call_with_retry(fn ->
          call_llm(llm_config, messages, max_tokens, adapter)
        end)

      case result do
        {:ok, response} ->
          process_extraction_response(response, json_schema, schema)

        {:error, reason} ->
          {:error, reason}
      end
    end
  end

  # Config extraction - handle both atom and string keys
  defp get_config(config, key, default) do
    config[key] || config[String.to_atom(key)] || default
  end

  # Get input text from context - check for configured input_field or use common patterns
  defp get_input_text(context, config) do
    input_field = get_config(config, "input_field", nil)

    cond do
      input_field && Map.has_key?(context, input_field) ->
        to_string(context[input_field])

      input_field && Map.has_key?(context, String.to_atom(input_field)) ->
        to_string(context[String.to_atom(input_field)])

      Map.has_key?(context, "text") ->
        to_string(context["text"])

      Map.has_key?(context, :text) ->
        to_string(context[:text])

      Map.has_key?(context, "input") ->
        to_string(context["input"])

      Map.has_key?(context, :input) ->
        to_string(context[:input])

      Map.has_key?(context, "body") ->
        to_string(context["body"])

      Map.has_key?(context, :body) ->
        to_string(context[:body])

      true ->
        # Fallback: stringify entire context
        Jason.encode!(context)
    end
  end

  # Parse fields from JSON string or map
  defp parse_fields(fields) when is_binary(fields) do
    case Jason.decode(fields) do
      {:ok, parsed} -> {:ok, parsed}
      {:error, _} -> {:error, {:invalid_fields, "Fields must be valid JSON"}}
    end
  end

  defp parse_fields(fields) when is_map(fields), do: {:ok, fields}
  defp parse_fields(_), do: {:error, {:invalid_fields, "Fields must be a JSON string or map"}}

  # Convert simplified schema to JSON Schema format
  # Input: {"name": "string", "email": "string"}
  # Output: {"type": "object", "properties": {"name": {"type": "string"}, ...}}
  defp normalize_schema(fields) when is_map(fields) do
    properties = convert_properties(fields)

    json_schema = %{
      "type" => "object",
      "properties" => properties
    }

    {:ok, json_schema}
  end

  defp normalize_schema(_), do: {:error, {:invalid_schema, "Schema must be a map"}}

  defp convert_properties(fields) when is_map(fields) do
    Enum.into(fields, %{}, fn {key, value} ->
      {key, convert_field_type(value)}
    end)
  end

  defp convert_field_type(type) when is_binary(type) do
    # Simple type: "string", "number", "integer", "boolean", "array"
    case type do
      "array" -> %{"type" => "array", "items" => %{"type" => "string"}}
      _ -> %{"type" => type}
    end
  end

  defp convert_field_type(nested) when is_map(nested) do
    # Check if this is already a JSON Schema type definition
    if Map.has_key?(nested, "type") do
      # Already a proper schema definition, return as-is
      nested
    else
      # Nested object: {"person": {"name": "string", "age": "number"}}
      %{
        "type" => "object",
        "properties" => convert_properties(nested)
      }
    end
  end

  defp convert_field_type(_), do: %{"type" => "string"}

  # Build LLM config - follows AIPrompt pattern exactly
  defp build_llm_config(nil, model) do
    # No credential - use local LM Studio (development only)
    {:ok,
     %{
       provider: "openai_compatible",
       api_key: "lm-studio",
       base_url: "http://localhost:1234/v1",
       model: model
     }}
  end

  defp build_llm_config(credential_id, model) do
    credential = Credentials.get_credential!(credential_id)

    case Credentials.get_config(credential) do
      {:ok, config} ->
        {:ok,
         %{
           provider: credential.provider,
           api_key: config["api_key"],
           base_url: config["base_url"],
           model: model
         }}

      {:error, reason} ->
        {:error, {:credential_error, reason}}
    end
  end

  # Build messages for extraction
  defp build_extract_messages(text, json_schema, instructions) do
    schema_json = Jason.encode!(json_schema, pretty: true)

    instruction_part =
      if instructions && instructions != "" do
        "\n\nAdditional instructions: #{instructions}"
      else
        ""
      end

    system_prompt = """
    You are a data extraction assistant. Extract structured data from the given text according to the schema.

    Schema:
    #{schema_json}#{instruction_part}

    Respond with ONLY valid JSON matching the schema. For missing information, use null.
    Do not include any explanation, just the JSON object.
    """

    [
      %{role: "system", content: system_prompt},
      %{role: "user", content: text}
    ]
  end

  # Call LLM with configured options
  defp call_llm(llm_config, messages, max_tokens, adapter) do
    opts =
      [temperature: @default_temperature, max_tokens: max_tokens]
      |> then(fn opts -> if adapter, do: [{:adapter, adapter} | opts], else: opts end)

    LLM.chat_with_config(
      llm_config.provider,
      llm_config,
      messages,
      opts
    )
  end

  # Process extraction response
  defp process_extraction_response(response, json_schema, original_fields) do
    content = response.content

    case LLMUtils.parse_json_response(content) do
      {:ok, data} ->
        # Validate against schema, apply type coercion, ensure all fields
        data
        |> validate_against_schema(json_schema)
        |> coerce_values(original_fields)
        |> ensure_all_fields(original_fields)
        |> wrap_result()

      {:error, :invalid_json} ->
        {:error, {:extraction_failed, "LLM returned invalid JSON"}}
    end
  end

  # Validate extracted data against schema using ex_json_schema
  defp validate_against_schema(data, schema) do
    try do
      resolved = ExJsonSchema.Schema.resolve(schema)

      case ExJsonSchema.Validator.validate(resolved, data) do
        :ok ->
          data

        {:error, errors} ->
          # Log validation errors but still return data
          # Missing fields will get null values in ensure_all_fields
          Logger.debug("Schema validation errors: #{inspect(errors)}")
          data
      end
    rescue
      e ->
        Logger.warning("Schema validation failed: #{Exception.message(e)}")
        data
    end
  end

  # Apply type coercion to extracted values
  defp coerce_values(data, fields) when is_map(data) and is_map(fields) do
    Enum.into(fields, %{}, fn {key, type} ->
      value = Map.get(data, key) || Map.get(data, String.to_atom(key))
      coerced = coerce_value(value, type)
      {key, coerced}
    end)
  end

  defp coerce_values(data, _fields), do: data

  # Coerce single value to target type
  # String to number
  defp coerce_value(value, "number") when is_number(value), do: value

  defp coerce_value(value, "number") when is_binary(value) do
    case Float.parse(value) do
      {num, _} -> num
      :error -> nil
    end
  end

  # String to integer
  defp coerce_value(value, "integer") when is_integer(value), do: value

  defp coerce_value(value, "integer") when is_float(value), do: trunc(value)

  defp coerce_value(value, "integer") when is_binary(value) do
    case Integer.parse(value) do
      {num, _} -> num
      :error -> nil
    end
  end

  # String to boolean
  defp coerce_value(value, "boolean") when is_boolean(value), do: value

  defp coerce_value(value, "boolean") when is_binary(value) do
    case String.downcase(value) do
      "true" -> true
      "false" -> false
      _ -> nil
    end
  end

  # Number to string
  defp coerce_value(value, "string") when is_binary(value), do: value
  defp coerce_value(value, "string") when is_number(value), do: to_string(value)
  defp coerce_value(value, "string") when is_atom(value), do: to_string(value)

  # Nested objects - recursively coerce
  defp coerce_value(value, nested_spec) when is_map(value) and is_map(nested_spec) do
    coerce_values(value, nested_spec)
  end

  # Arrays
  defp coerce_value(value, "array") when is_list(value), do: value
  defp coerce_value(value, _type) when is_list(value), do: value

  # Keep value as-is if already correct type
  defp coerce_value(nil, _type), do: nil

  # Catch-all: return value as-is (let validation handle it)
  defp coerce_value(value, _type), do: value

  # Ensure all schema fields exist (add null for missing)
  defp ensure_all_fields(data, fields) when is_map(fields) do
    Enum.reduce(fields, data, fn {key, type}, acc ->
      if Map.has_key?(acc, key) do
        # Check if type is a nested object spec (map without "type" key)
        if is_nested_spec?(type) do
          # Nested object - ensure nested fields too
          nested_value = Map.get(acc, key) || %{}
          Map.put(acc, key, ensure_all_fields(nested_value, type))
        else
          acc
        end
      else
        # Add null for missing field
        Map.put(acc, key, nil)
      end
    end)
  end

  defp ensure_all_fields(data, _fields), do: data

  # Check if a type spec is a nested object (map without "type" key)
  defp is_nested_spec?(spec) when is_map(spec), do: not Map.has_key?(spec, "type")
  defp is_nested_spec?(_), do: false

  # Wrap result in expected output format
  defp wrap_result(data) do
    {:ok, %{data: data}}
  end
end
