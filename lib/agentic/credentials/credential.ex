defmodule Agentic.Credentials.Credential do
  use Ecto.Schema
  import Ecto.Changeset

  @providers ~w(openai anthropic lm_studio whatsapp smtp imap generic stripe)

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "credentials" do
    field :name, :string
    field :provider, :string
    field :config, :binary

    belongs_to :organization, Agentic.Accounts.Organization

    timestamps(type: :utc_datetime)
  end

  def changeset(credential, attrs) do
    credential
    |> cast(attrs, [:name, :provider, :config, :organization_id])
    |> validate_required([:name, :provider, :organization_id])
    |> validate_inclusion(:provider, @providers)
    |> unique_constraint([:organization_id, :name])
    |> foreign_key_constraint(:organization_id)
  end

  def providers, do: @providers
end
