defmodule Agentic.Knowledge.KnowledgeSource do
  @moduledoc """
  Schema for knowledge sources - uploaded documents that provide context to agents.

  A knowledge source represents a single document (PDF, text, markdown) that has been
  uploaded and processed. The document goes through several statuses during processing:
  uploading -> extracting_text -> chunking -> embedding -> ready

  Each source belongs to an organization and contains multiple chunks that store
  the embedded text segments.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @statuses ~w(uploading extracting_text chunking embedding ready failed)
  @file_types ~w(pdf text markdown)

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "knowledge_sources" do
    field :name, :string
    field :file_name, :string
    field :file_type, :string
    field :file_size, :integer
    field :status, :string, default: "uploading"
    field :chunk_count, :integer, default: 0
    field :error_message, :string
    field :sanitization_log, {:array, :map}, default: []

    belongs_to :organization, Agentic.Accounts.Organization
    has_many :chunks, Agentic.Knowledge.KnowledgeChunk

    timestamps(type: :utc_datetime)
  end

  @doc """
  Changeset for creating or updating a knowledge source.
  """
  def changeset(knowledge_source, attrs) do
    knowledge_source
    |> cast(attrs, [
      :name,
      :file_name,
      :file_type,
      :file_size,
      :status,
      :chunk_count,
      :error_message,
      :sanitization_log,
      :organization_id
    ])
    |> validate_required([:name, :file_name, :file_type, :organization_id])
    |> validate_inclusion(:status, @statuses)
    |> validate_inclusion(:file_type, @file_types)
    |> foreign_key_constraint(:organization_id)
  end

  @doc """
  Returns the list of valid statuses.
  """
  def statuses, do: @statuses

  @doc """
  Returns the list of valid file types.
  """
  def file_types, do: @file_types
end
