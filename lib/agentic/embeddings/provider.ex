defmodule Agentic.Embeddings.Provider do
  @moduledoc """
  Behaviour for embedding providers.

  Embedding providers generate vector representations of text for semantic search.
  """

  @type embedding :: [float()]

  @doc "Generate embedding for a single text"
  @callback embed(text :: String.t(), opts :: keyword()) :: {:ok, embedding()} | {:error, term()}

  @doc "Generate embeddings for multiple texts in batch"
  @callback embed_batch(texts :: [String.t()], opts :: keyword()) ::
              {:ok, [embedding()]} | {:error, term()}

  @doc "Return the dimension of embeddings from this provider"
  @callback dimension() :: pos_integer()
end
