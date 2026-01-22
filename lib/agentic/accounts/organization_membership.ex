defmodule Agentic.Accounts.OrganizationMembership do
  use Ecto.Schema
  import Ecto.Changeset

  @roles ~w(owner admin member)

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "organization_memberships" do
    field :role, :string, default: "member"

    belongs_to :organization, Agentic.Accounts.Organization
    belongs_to :user, Agentic.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def changeset(membership, attrs) do
    membership
    |> cast(attrs, [:role, :organization_id, :user_id])
    |> validate_required([:role, :organization_id, :user_id])
    |> validate_inclusion(:role, @roles)
    |> foreign_key_constraint(:organization_id)
    |> foreign_key_constraint(:user_id)
    |> unique_constraint([:organization_id, :user_id])
  end

  def roles, do: @roles
end
