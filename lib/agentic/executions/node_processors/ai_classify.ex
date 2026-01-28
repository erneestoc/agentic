defmodule Agentic.Executions.NodeProcessors.AIClassify do
  @moduledoc """
  Processor for AI Classify nodes.

  Categorizes input text into user-defined categories using LLM.
  Supports single-label and multi-label classification with confidence scores.
  """

  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  alias Agentic.Credentials
  alias Agentic.LLM
  alias Agentic.Executions.LLMUtils

  @default_model "gpt-4o-mini"
  @default_temperature 0.1
  @default_max_tokens 1024

  @impl true
  def execute(node, context) do
    config = node.config

    # Extract configuration with atom/string key handling
    categories = get_config(config, :categories, [])
    instructions = get_config(config, :instructions, nil)
    credential_id = get_config(config, :credential_id, nil)
    model = get_config(config, :model, @default_model)
    multi_label = get_config(config, :multi_label, false)
    max_tokens = get_config(config, :max_tokens, @default_max_tokens)
    adapter = get_config(config, :llm_adapter, nil)

    # Validate categories
    if categories == [] do
      {:error, :no_categories_defined}
    else
      # Get input text from context
      case get_input_text(context, config) do
        {:ok, text} ->
          classify_text(
            text,
            categories,
            instructions,
            credential_id,
            model,
            multi_label,
            max_tokens,
            adapter
          )

        {:error, reason} ->
          {:error, reason}
      end
    end
  end

  # Config extraction - handle both atom and string keys
  defp get_config(config, key, default) when is_atom(key) do
    config[key] || config[to_string(key)] || default
  end

  # Get input text from context - look for configured field, "text", or "input"
  defp get_input_text(context, config) do
    input_field = get_config(config, :input_field, nil)

    text =
      cond do
        input_field && Map.has_key?(context, input_field) ->
          Map.get(context, input_field)

        input_field && Map.has_key?(context, to_string(input_field)) ->
          Map.get(context, to_string(input_field))

        Map.has_key?(context, "text") ->
          Map.get(context, "text")

        Map.has_key?(context, :text) ->
          Map.get(context, :text)

        Map.has_key?(context, "input") ->
          Map.get(context, "input")

        Map.has_key?(context, :input) ->
          Map.get(context, :input)

        true ->
          nil
      end

    case text do
      nil -> {:error, :no_input_text}
      text when is_binary(text) -> {:ok, text}
      other -> {:ok, to_string(other)}
    end
  end

  defp classify_text(
         text,
         categories,
         instructions,
         credential_id,
         model,
         multi_label,
         max_tokens,
         adapter
       ) do
    with {:ok, llm_config} <- build_llm_config(credential_id, model) do
      system_prompt = build_classify_prompt(categories, multi_label, instructions)

      messages = [
        %{role: "system", content: system_prompt},
        %{role: "user", content: text}
      ]

      opts =
        [temperature: @default_temperature, max_tokens: max_tokens]
        |> then(fn opts -> if adapter, do: [{:adapter, adapter} | opts], else: opts end)

      llm_call = fn ->
        LLM.chat_with_config(
          llm_config.provider,
          llm_config,
          messages,
          opts
        )
      end

      case LLMUtils.call_with_retry(llm_call) do
        {:ok, response} ->
          parse_classification(response.content, categories, multi_label)

        {:error, reason} ->
          {:error, {:llm_error, reason}}
      end
    end
  end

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

  # Build system prompt for classification
  defp build_classify_prompt(categories, multi_label, instructions) do
    categories_json = Jason.encode!(categories)

    mode_instruction =
      if multi_label do
        ~s|Respond with ONLY valid JSON in this exact format:
{"classifications": [{"category": "category_name", "confidence": 0.95}]}

Include all categories that apply with their confidence scores.|
      else
        ~s|Respond with ONLY valid JSON in this exact format:
{"category": "category_name", "confidence": 0.95}|
      end

    instructions_section =
      if instructions && instructions != "" do
        "\nAdditional context: #{instructions}\n"
      else
        ""
      end

    """
    You are a text classifier. Classify the given text into #{if multi_label, do: "one or more", else: "exactly one"} of the provided categories.

    Categories: #{categories_json}
    #{instructions_section}
    #{mode_instruction}

    Rules:
    - confidence is a number between 0 and 1
    - Only use categories from the provided list
    - If no category fits well, use the closest match with lower confidence
    """
  end

  # Parse LLM response into classification result
  defp parse_classification(response, categories, multi_label) do
    case LLMUtils.parse_json_response(response) do
      {:ok, parsed} ->
        if multi_label do
          parse_multi_label_result(parsed, categories)
        else
          parse_single_label_result(parsed, categories)
        end

      {:error, :invalid_json} ->
        {:error, {:parse_error, "Invalid JSON response from LLM"}}
    end
  end

  defp parse_single_label_result(parsed, categories) do
    category = parsed["category"]
    confidence = parsed["confidence"]

    validated_category = validate_category(category, categories)
    clamped_confidence = LLMUtils.clamp_confidence(confidence)

    {:ok, %{category: validated_category, confidence: clamped_confidence}}
  end

  defp parse_multi_label_result(parsed, categories) do
    classifications = parsed["classifications"] || []

    validated_classifications =
      classifications
      |> Enum.map(fn item ->
        category = item["category"]
        confidence = item["confidence"]

        %{
          category: validate_category(category, categories),
          confidence: LLMUtils.clamp_confidence(confidence)
        }
      end)

    {:ok, %{classifications: validated_classifications}}
  end

  # Validate category against allowed list, return "unknown" if not found
  defp validate_category(category, categories) when is_binary(category) do
    if category in categories do
      category
    else
      "unknown"
    end
  end

  defp validate_category(_category, _categories), do: "unknown"
end
