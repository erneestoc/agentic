defmodule Agentic.Integrations.Integration do
  use Ecto.Schema
  import Ecto.Changeset

  @types ~w(whatsapp email http generic slack sms)
  @statuses ~w(inactive active error)

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "integrations" do
    field :type, :string
    field :name, :string
    field :config, :map, default: %{}
    field :status, :string, default: "inactive"
    field :webhook_token, :string
    field :last_synced_at, :utc_datetime

    belongs_to :organization, Agentic.Accounts.Organization
    belongs_to :credential, Agentic.Credentials.Credential

    timestamps(type: :utc_datetime)
  end

  def changeset(integration, attrs) do
    integration
    |> cast(attrs, [
      :type,
      :name,
      :config,
      :status,
      :webhook_token,
      :last_synced_at,
      :organization_id,
      :credential_id
    ])
    |> validate_required([:type, :name, :organization_id])
    |> validate_inclusion(:type, @types)
    |> validate_inclusion(:status, @statuses)
    |> maybe_generate_webhook_token()
    |> unique_constraint(:webhook_token)
    |> foreign_key_constraint(:organization_id)
    |> foreign_key_constraint(:credential_id)
  end

  defp maybe_generate_webhook_token(changeset) do
    if get_field(changeset, :webhook_token) == nil do
      put_change(changeset, :webhook_token, generate_token())
    else
      changeset
    end
  end

  defp generate_token do
    :crypto.strong_rand_bytes(32) |> Base.url_encode64(padding: false)
  end

  def types, do: @types
  def statuses, do: @statuses
end
