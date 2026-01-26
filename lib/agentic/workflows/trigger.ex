defmodule Agentic.Workflows.Trigger do
  use Ecto.Schema
  import Ecto.Changeset

  @trigger_types ~w(webhook schedule email whatsapp manual stripe)

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "workflow_triggers" do
    field :type, :string
    field :config, :map, default: %{}
    field :webhook_token, :string
    field :enabled, :boolean, default: true

    belongs_to :workflow, Agentic.Workflows.Workflow

    timestamps(type: :utc_datetime)
  end

  def changeset(trigger, attrs) do
    trigger
    |> cast(attrs, [:type, :config, :webhook_token, :enabled, :workflow_id])
    |> validate_required([:type, :workflow_id])
    |> validate_inclusion(:type, @trigger_types)
    |> maybe_generate_webhook_token()
    |> unique_constraint(:webhook_token)
    |> foreign_key_constraint(:workflow_id)
  end

  defp maybe_generate_webhook_token(changeset) do
    type = get_field(changeset, :type)
    token = get_field(changeset, :webhook_token)

    if type == "webhook" && is_nil(token) do
      put_change(changeset, :webhook_token, generate_token())
    else
      changeset
    end
  end

  defp generate_token do
    :crypto.strong_rand_bytes(32) |> Base.url_encode64(padding: false)
  end

  def trigger_types, do: @trigger_types
end
