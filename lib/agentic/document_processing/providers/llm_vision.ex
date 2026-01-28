defmodule Agentic.DocumentProcessing.Providers.LLMVision do
  @moduledoc """
  LLM Vision provider for document text extraction.

  Uses LLM vision APIs (Claude, GPT-4) to extract text from images and PDFs.
  Both Anthropic and OpenAI-compatible providers are supported with their
  respective message formats.
  """

  @behaviour Agentic.DocumentProcessing.Providers.Behaviour

  require Logger

  alias Agentic.Credentials
  alias Agentic.LLM

  @supported_formats ~w(jpeg jpg png gif webp pdf)

  @extraction_prompt """
  Extract all text from this document exactly as it appears.
  Preserve the original formatting, including:
  - Line breaks and paragraph structure
  - Headers and section titles
  - List items and bullet points
  - Table structure (if present)

  Return only the extracted text, no commentary.
  """

  @impl true
  def supported_formats, do: @supported_formats

  @impl true
  def extract_text(document, opts) do
    media_type = Keyword.get(opts, :media_type, "image/png")
    output_mode = Keyword.get(opts, :output_mode, :plain_text)

    with {:ok, llm_config} <- build_llm_config(opts[:credential]),
         {:ok, messages} <- build_vision_messages(document, media_type, output_mode, opts) do
      call_llm(llm_config, messages, output_mode, opts)
    end
  end

  # Build LLM config from credential
  defp build_llm_config(nil) do
    # No credential - use local LM Studio (development only)
    {:ok,
     %{
       provider: "openai_compatible",
       api_key: "lm-studio",
       base_url: "http://localhost:1234/v1",
       model: "gpt-4o-mini"
     }}
  end

  defp build_llm_config(credential) when is_map(credential) do
    case Credentials.get_config(credential) do
      {:ok, config} ->
        {:ok,
         %{
           provider: credential.provider,
           api_key: config["api_key"],
           base_url: config["base_url"],
           model: config["model"] || default_model_for_provider(credential.provider)
         }}

      {:error, reason} ->
        {:error, {:credential_error, reason}}
    end
  end

  defp build_llm_config(credential_id)
       when is_binary(credential_id) or is_integer(credential_id) do
    credential = Credentials.get_credential!(credential_id)
    build_llm_config(credential)
  end

  defp default_model_for_provider("anthropic"), do: "claude-sonnet-4-20250514"
  defp default_model_for_provider(_), do: "gpt-4o-mini"

  # Build vision messages based on provider and document type
  defp build_vision_messages(document, media_type, output_mode, opts) do
    base64_data = Base.encode64(document)
    prompt = build_prompt(output_mode, opts)
    provider = get_provider_from_opts(opts)

    messages =
      if provider == "anthropic" do
        build_anthropic_messages(base64_data, media_type, prompt)
      else
        build_openai_messages(base64_data, media_type, prompt)
      end

    {:ok, messages}
  end

  defp get_provider_from_opts(opts) do
    case opts[:credential] do
      nil -> "openai_compatible"
      %{provider: provider} -> provider
      credential when is_map(credential) -> credential[:provider] || credential["provider"]
      _ -> "openai_compatible"
    end
  end

  # Anthropic message format - supports both images and PDFs natively
  defp build_anthropic_messages(base64_data, media_type, prompt) do
    content_block =
      if String.starts_with?(media_type, "application/pdf") do
        # PDF document block
        %{
          type: "document",
          source: %{
            type: "base64",
            media_type: "application/pdf",
            data: base64_data
          }
        }
      else
        # Image block
        %{
          type: "image",
          source: %{
            type: "base64",
            media_type: media_type,
            data: base64_data
          }
        }
      end

    [
      %{
        role: "user",
        content: [
          content_block,
          %{type: "text", text: prompt}
        ]
      }
    ]
  end

  # OpenAI message format - images via data URLs
  # Note: OpenAI doesn't support PDFs directly, so we pass as image (vision API handles conversion)
  defp build_openai_messages(base64_data, media_type, prompt) do
    data_url = "data:#{media_type};base64,#{base64_data}"

    [
      %{
        role: "user",
        content: [
          %{type: "image_url", image_url: %{url: data_url}},
          %{type: "text", text: prompt}
        ]
      }
    ]
  end

  # Build extraction prompt based on output mode
  defp build_prompt(:plain_text, _opts), do: @extraction_prompt

  defp build_prompt(:by_page, _opts) do
    """
    #{@extraction_prompt}

    If this document has multiple pages, separate each page's content with:
    --- PAGE [N] ---
    where [N] is the page number.
    """
  end

  defp build_prompt(:json_schema, opts) do
    schema = Keyword.get(opts, :schema, %{})
    schema_json = Jason.encode!(schema, pretty: true)

    """
    Extract information from this document according to the following JSON schema:

    #{schema_json}

    Return ONLY valid JSON matching this schema. For missing information, use null.
    Do not include any explanation, just the JSON object.
    """
  end

  # Call LLM and process response
  defp call_llm(llm_config, messages, output_mode, _opts) do
    case LLM.chat_with_config(llm_config.provider, llm_config, messages, max_tokens: 4096) do
      {:ok, %{content: text}} ->
        process_response(text, output_mode)

      {:error, reason} ->
        Logger.error("LLM Vision extraction failed: #{inspect(reason)}")
        {:error, {:llm_error, reason}}
    end
  end

  # Process LLM response based on output mode
  defp process_response(text, :plain_text) do
    {:ok,
     %{
       text: text,
       pages: [],
       metadata: %{},
       confidence: nil
     }}
  end

  defp process_response(text, :by_page) do
    pages = parse_pages(text)

    {:ok,
     %{
       text: text,
       pages: pages,
       metadata: %{page_count: length(pages)},
       confidence: nil
     }}
  end

  defp process_response(text, :json_schema) do
    case Jason.decode(text) do
      {:ok, data} ->
        {:ok,
         %{
           text: Jason.encode!(data),
           pages: [],
           metadata: %{structured: true},
           confidence: nil,
           data: data
         }}

      {:error, _} ->
        # Try to extract JSON from markdown code blocks
        case extract_json_from_text(text) do
          {:ok, data} ->
            {:ok,
             %{
               text: Jason.encode!(data),
               pages: [],
               metadata: %{structured: true},
               confidence: nil,
               data: data
             }}

          :error ->
            {:error, {:json_parse_error, "LLM returned invalid JSON"}}
        end
    end
  end

  # Parse page markers from response
  defp parse_pages(text) do
    # Split by page markers like "--- PAGE 1 ---"
    parts = String.split(text, ~r/---\s*PAGE\s+\d+\s*---/i)

    parts
    |> Enum.with_index(1)
    |> Enum.map(fn {content, page_num} ->
      %{page: page_num, text: String.trim(content)}
    end)
    |> Enum.filter(fn %{text: t} -> t != "" end)
  end

  # Extract JSON from markdown code blocks or raw text
  defp extract_json_from_text(text) do
    # Try to find JSON in code blocks
    case Regex.run(~r/```(?:json)?\s*\n?([\s\S]*?)\n?```/, text) do
      [_, json_str] ->
        case Jason.decode(String.trim(json_str)) do
          {:ok, data} -> {:ok, data}
          {:error, _} -> :error
        end

      nil ->
        :error
    end
  end
end
