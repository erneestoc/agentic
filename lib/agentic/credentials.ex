defmodule Agentic.Credentials do
  @moduledoc """
  The Credentials context manages encrypted credentials for integrations
  and LLM providers.
  """

  import Ecto.Query, warn: false
  alias Agentic.Repo
  alias Agentic.Credentials.Credential
  alias Agentic.Accounts.Organization

  @doc """
  Lists all credentials for an organization.
  """
  def list_credentials(%Organization{} = org) do
    Credential
    |> where([c], c.organization_id == ^org.id)
    |> order_by([c], asc: c.name)
    |> Repo.all()
  end

  @doc """
  Lists credentials for an organization filtered by provider.
  """
  def list_credentials_by_provider(%Organization{} = org, provider) do
    Credential
    |> where([c], c.organization_id == ^org.id and c.provider == ^provider)
    |> order_by([c], asc: c.name)
    |> Repo.all()
  end

  @doc """
  Gets a single credential.

  Raises `Ecto.NoResultsError` if the Credential does not exist.
  """
  def get_credential!(id), do: Repo.get!(Credential, id)

  @doc """
  Gets a credential by ID, scoped to an organization.

  Raises `Ecto.NoResultsError` if the Credential does not exist or belongs to a different org.
  """
  def get_credential!(%Organization{} = org, id) do
    Credential
    |> where([c], c.id == ^id and c.organization_id == ^org.id)
    |> Repo.one!()
  end

  @doc """
  Gets a credential by name within an organization.
  """
  def get_credential_by_name(%Organization{} = org, name) do
    Repo.get_by(Credential, organization_id: org.id, name: name)
  end

  @doc """
  Creates a credential with encrypted config.
  """
  def create_credential(%Organization{} = org, attrs) do
    attrs = encrypt_config(attrs)

    %Credential{organization_id: org.id}
    |> Credential.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Updates a credential.
  """
  def update_credential(%Credential{} = credential, attrs) do
    attrs = encrypt_config(attrs)

    credential
    |> Credential.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Deletes a credential.
  """
  def delete_credential(%Credential{} = credential) do
    Repo.delete(credential)
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking credential changes.
  """
  def change_credential(%Credential{} = credential, attrs \\ %{}) do
    Credential.changeset(credential, attrs)
  end

  @doc """
  Decrypts and returns the config for a credential.

  Returns `{:ok, config}` on success or `{:error, reason}` on failure.

  ## Examples

      iex> get_config(valid_credential)
      {:ok, %{"api_key" => "secret"}}

      iex> get_config(invalid_credential)
      {:error, {:decryption_failed, :decryption_failed}}

  """
  def get_config(%Credential{config: encrypted_config}) when is_binary(encrypted_config) do
    case decrypt_config(encrypted_config) do
      {:ok, config} ->
        {:ok, config}

      {:error, reason} ->
        require Logger
        Logger.error("Credential decryption failed: #{inspect(reason)}")
        {:error, {:decryption_failed, reason}}
    end
  end

  def get_config(%Credential{config: nil}), do: {:error, :no_config}
  def get_config(%Credential{config: _}), do: {:error, :invalid_credential}
  def get_config(_), do: {:error, :invalid_credential}

  @doc """
  Decrypts and returns the config for a credential, raising on failure.

  Raises `Agentic.CredentialError` if decryption fails.

  ## Examples

      iex> get_config!(valid_credential)
      %{"api_key" => "secret"}

      iex> get_config!(invalid_credential)
      ** (Agentic.CredentialError) Failed to decrypt credential configuration

  """
  def get_config!(%Credential{} = credential) do
    case get_config(credential) do
      {:ok, config} -> config
      {:error, reason} -> raise Agentic.CredentialError, reason: reason
    end
  end

  @doc """
  Gets a specific key from the decrypted config.

  Returns `nil` if the credential config cannot be decrypted or the key doesn't exist.
  """
  def get_config_value(%Credential{} = credential, key) do
    case get_config(credential) do
      {:ok, config} ->
        Map.get(config, key) || Map.get(config, to_string(key))

      {:error, _reason} ->
        nil
    end
  end

  @doc """
  Validates Stripe API credentials before saving.

  Checks that test_secret_key is present and starts with "sk_test_",
  live_secret_key (if provided) starts with "sk_live_",
  and verifies each secret key by calling the Stripe Balance API.

  Webhook secrets are not validated via API (only verifiable on webhook receipt).

  Returns `:ok` or `{:error, errors}` where errors is a list of `{field, message}` tuples.
  """
  def validate_stripe_credentials(config) when is_map(config) do
    errors = []

    # Validate test_secret_key (required)
    errors =
      case config["test_secret_key"] do
        nil ->
          [{"test_secret_key", "is required"} | errors]

        "" ->
          [{"test_secret_key", "is required"} | errors]

        key when is_binary(key) ->
          if String.starts_with?(key, "sk_test_") do
            case verify_stripe_key(key) do
              :ok -> errors
              {:error, msg} -> [{"test_secret_key", msg} | errors]
            end
          else
            [{"test_secret_key", "must start with sk_test_"} | errors]
          end

        _ ->
          [{"test_secret_key", "must be a string"} | errors]
      end

    # Validate live_secret_key (optional)
    errors =
      case config["live_secret_key"] do
        nil ->
          errors

        "" ->
          errors

        key when is_binary(key) ->
          if String.starts_with?(key, "sk_live_") do
            case verify_stripe_key(key) do
              :ok -> errors
              {:error, msg} -> [{"live_secret_key", msg} | errors]
            end
          else
            [{"live_secret_key", "must start with sk_live_"} | errors]
          end

        _ ->
          [{"live_secret_key", "must be a string"} | errors]
      end

    case errors do
      [] -> :ok
      errors -> {:error, Enum.reverse(errors)}
    end
  end

  def validate_stripe_credentials(_), do: {:error, [{"config", "must be a map"}]}

  defp verify_stripe_key(api_key) do
    case Stripe.Balance.retrieve(%{}, api_key: api_key) do
      {:ok, _balance} -> :ok
      {:error, %Stripe.Error{message: message}} -> {:error, "invalid key: #{message}"}
      {:error, _} -> {:error, "could not verify key"}
    end
  end

  ## Encryption helpers

  defp encrypt_config(%{config: config} = attrs) when is_map(config) do
    encrypted = encrypt_map(config)
    Map.put(attrs, :config, encrypted)
  end

  defp encrypt_config(%{"config" => config} = attrs) when is_map(config) do
    encrypted = encrypt_map(config)
    Map.put(attrs, "config", encrypted)
  end

  defp encrypt_config(attrs), do: attrs

  defp encrypt_map(config) do
    config
    |> Jason.encode!()
    |> encrypt_string()
  end

  defp encrypt_string(plaintext) do
    # Use a simple encryption scheme for now
    # In production, this should use Cloak with proper key management
    key = get_encryption_key()
    iv = :crypto.strong_rand_bytes(16)
    {ciphertext, tag} = :crypto.crypto_one_time_aead(:aes_256_gcm, key, iv, plaintext, "", true)
    iv <> tag <> ciphertext
  end

  defp decrypt_config(encrypted) when is_binary(encrypted) do
    try do
      key = get_encryption_key()
      <<iv::binary-16, tag::binary-16, ciphertext::binary>> = encrypted
      plaintext = :crypto.crypto_one_time_aead(:aes_256_gcm, key, iv, ciphertext, "", tag, false)
      {:ok, Jason.decode!(plaintext)}
    rescue
      _ -> {:error, :decryption_failed}
    end
  end

  defp get_encryption_key do
    # In production, this should come from environment variables or a key management service
    Application.get_env(:agentic, :encryption_key, default_key())
  end

  defp default_key do
    # Generate a deterministic key for development (32 bytes for AES-256)
    :crypto.hash(:sha256, "agentic_development_key_change_in_production")
  end
end
