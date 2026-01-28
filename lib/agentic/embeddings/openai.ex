defmodule Agentic.Embeddings.OpenAI do
  @moduledoc """
  OpenAI embeddings provider using text-embedding-3-small model.
  """

  @behaviour Agentic.Embeddings.Provider

  alias Agentic.Credentials

  require Logger

  @default_base_url "https://api.openai.com/v1"
  @model "text-embedding-3-small"
  @dimension 1536

  defp base_url do
    Application.get_env(:agentic, __MODULE__, [])
    |> Keyword.get(:base_url, @default_base_url)
  end

  @impl true
  def embed(text, opts \\ []) do
    case embed_batch([text], opts) do
      {:ok, [embedding]} -> {:ok, embedding}
      {:error, reason} -> {:error, reason}
    end
  end

  @impl true
  def embed_batch(texts, opts \\ []) do
    credential_id = Keyword.fetch!(opts, :credential_id)

    with {:ok, api_key} <- get_api_key(credential_id) do
      call_embeddings_api(api_key, texts)
    end
  end

  @impl true
  def dimension, do: @dimension

  defp get_api_key(credential_id) do
    credential = Credentials.get_credential!(credential_id)

    case Credentials.get_config(credential) do
      {:ok, config} -> {:ok, config["api_key"]}
      {:error, reason} -> {:error, {:credential_error, reason}}
    end
  end

  defp call_embeddings_api(api_key, texts) do
    url = "#{base_url()}/embeddings"

    body = %{
      input: texts,
      model: @model
    }

    headers = [
      {"content-type", "application/json"},
      {"authorization", "Bearer #{api_key}"}
    ]

    case Req.post(url, json: body, headers: headers, receive_timeout: 30_000) do
      {:ok, %{status: 200, body: %{"data" => data}}} ->
        embeddings =
          data
          |> Enum.sort_by(& &1["index"])
          |> Enum.map(& &1["embedding"])

        {:ok, embeddings}

      {:ok, %{status: status, body: body}} ->
        Logger.error("OpenAI embeddings API error: status=#{status} body=#{inspect(body)}")
        {:error, {:api_error, status, body}}

      {:error, reason} ->
        Logger.error("OpenAI embeddings request failed: #{inspect(reason)}")
        {:error, {:request_failed, reason}}
    end
  end
end
