defmodule Agentic.Integrations.EmailInbox do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "email_inboxes" do
    field :email_address, :string
    field :imap_host, :string
    field :imap_port, :integer
    field :imap_username, :string
    field :imap_password_encrypted, :binary
    field :last_uid, :integer
    field :polling_enabled, :boolean, default: true

    belongs_to :integration, Agentic.Integrations.Integration

    timestamps(type: :utc_datetime)
  end

  def changeset(inbox, attrs) do
    inbox
    |> cast(attrs, [
      :email_address,
      :imap_host,
      :imap_port,
      :imap_username,
      :last_uid,
      :polling_enabled,
      :integration_id
    ])
    |> validate_required([:email_address, :integration_id])
    |> validate_format(:email_address, ~r/^[^@,;\s]+@[^@,;\s]+$/)
    |> unique_constraint(:email_address)
    |> foreign_key_constraint(:integration_id)
  end

  def password_changeset(inbox, password) do
    encrypted = encrypt_password(password)
    change(inbox, imap_password_encrypted: encrypted)
  end

  defp encrypt_password(password) when is_binary(password) do
    key = get_encryption_key()
    iv = :crypto.strong_rand_bytes(16)
    {ciphertext, tag} = :crypto.crypto_one_time_aead(:aes_256_gcm, key, iv, password, "", true)
    iv <> tag <> ciphertext
  end

  def decrypt_password(%__MODULE__{imap_password_encrypted: encrypted})
      when is_binary(encrypted) do
    try do
      key = get_encryption_key()
      <<iv::binary-16, tag::binary-16, ciphertext::binary>> = encrypted
      {:ok, :crypto.crypto_one_time_aead(:aes_256_gcm, key, iv, ciphertext, "", tag, false)}
    rescue
      _ -> {:error, :decryption_failed}
    end
  end

  def decrypt_password(_), do: {:error, :no_password}

  defp get_encryption_key do
    Application.get_env(:agentic, :encryption_key, default_key())
  end

  defp default_key do
    :crypto.hash(:sha256, "agentic_development_key_change_in_production")
  end
end
