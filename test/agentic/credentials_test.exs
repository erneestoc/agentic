defmodule Agentic.CredentialsTest do
  use Agentic.DataCase, async: true

  import Agentic.Factory

  alias Agentic.Credentials
  alias Agentic.Credentials.Credential

  setup do
    org = insert(:organization)
    %{org: org}
  end

  describe "list_credentials/1" do
    test "returns credentials for an organization", %{org: org} do
      credential = insert(:credential, organization: org)
      other_org = insert(:organization)
      _other_credential = insert(:credential, organization: other_org)

      result = Credentials.list_credentials(org)

      assert length(result) == 1
      assert hd(result).id == credential.id
    end

    test "returns credentials ordered by name", %{org: org} do
      insert(:credential, organization: org, name: "Zebra Cred")
      insert(:credential, organization: org, name: "Alpha Cred")

      result = Credentials.list_credentials(org)

      assert [%{name: "Alpha Cred"}, %{name: "Zebra Cred"}] = result
    end

    test "returns empty list when org has no credentials", %{org: org} do
      assert Credentials.list_credentials(org) == []
    end
  end

  describe "list_credentials_by_provider/2" do
    test "returns credentials filtered by provider", %{org: org} do
      openai = insert(:credential, organization: org, provider: "openai")
      _anthropic = insert(:credential, organization: org, provider: "anthropic")

      result = Credentials.list_credentials_by_provider(org, "openai")

      assert length(result) == 1
      assert hd(result).id == openai.id
    end

    test "returns empty list when no credentials match provider", %{org: org} do
      insert(:credential, organization: org, provider: "openai")

      assert Credentials.list_credentials_by_provider(org, "stripe") == []
    end
  end

  describe "get_credential!/1" do
    test "returns credential by id", %{org: org} do
      credential = insert(:credential, organization: org)

      result = Credentials.get_credential!(credential.id)

      assert result.id == credential.id
      assert result.name == credential.name
    end

    test "raises on missing id" do
      assert_raise Ecto.NoResultsError, fn ->
        Credentials.get_credential!(Ecto.UUID.generate())
      end
    end
  end

  describe "get_credential!/2 (org-scoped)" do
    test "returns credential scoped to org", %{org: org} do
      credential = insert(:credential, organization: org)

      result = Credentials.get_credential!(org, credential.id)

      assert result.id == credential.id
    end

    test "raises when credential belongs to different org", %{org: org} do
      other_org = insert(:organization)
      credential = insert(:credential, organization: other_org)

      assert_raise Ecto.NoResultsError, fn ->
        Credentials.get_credential!(org, credential.id)
      end
    end
  end

  describe "get_credential_by_name/2" do
    test "returns credential by name within org", %{org: org} do
      credential = insert(:credential, organization: org, name: "My API Key")

      result = Credentials.get_credential_by_name(org, "My API Key")

      assert result.id == credential.id
    end

    test "returns nil when name not found", %{org: org} do
      assert Credentials.get_credential_by_name(org, "Nonexistent") == nil
    end
  end

  describe "create_credential/2" do
    test "creates credential with valid attrs and encrypts config", %{org: org} do
      attrs = %{
        name: "New OpenAI Key",
        provider: "openai",
        config: %{"api_key" => "sk-test-new-key"}
      }

      assert {:ok, credential} = Credentials.create_credential(org, attrs)

      assert credential.name == "New OpenAI Key"
      assert credential.provider == "openai"
      assert credential.organization_id == org.id
      # Config should be encrypted (binary, not a map)
      assert is_binary(credential.config)
    end

    test "create -> get_config round-trips correctly", %{org: org} do
      config = %{"api_key" => "sk-test-round-trip", "org_id" => "org-123"}

      {:ok, credential} =
        Credentials.create_credential(org, %{
          name: "Roundtrip Cred",
          provider: "openai",
          config: config
        })

      assert {:ok, decrypted} = Credentials.get_config(credential)
      assert decrypted == config
    end

    test "returns error with invalid attrs", %{org: org} do
      assert {:error, changeset} = Credentials.create_credential(org, %{})

      assert %{name: ["can't be blank"], provider: ["can't be blank"]} =
               errors_on(changeset)
    end

    test "returns error with invalid provider", %{org: org} do
      attrs = %{name: "Bad Provider", provider: "invalid_provider"}

      assert {:error, changeset} = Credentials.create_credential(org, attrs)

      assert %{provider: ["is invalid"]} = errors_on(changeset)
    end

    test "creates credential with empty config", %{org: org} do
      attrs = %{name: "Empty Config Cred", provider: "openai", config: %{}}

      assert {:ok, credential} = Credentials.create_credential(org, attrs)

      # Config is encrypted even when empty
      assert is_binary(credential.config)
    end

    test "handles string-keyed config attrs", %{org: org} do
      attrs = %{
        "name" => "String Key Cred",
        "provider" => "openai",
        "config" => %{"api_key" => "sk-string-key"}
      }

      assert {:ok, credential} = Credentials.create_credential(org, attrs)

      assert {:ok, %{"api_key" => "sk-string-key"}} = Credentials.get_config(credential)
    end
  end

  describe "update_credential/2" do
    test "updates credential attributes", %{org: org} do
      credential = insert(:credential, organization: org)

      assert {:ok, updated} = Credentials.update_credential(credential, %{name: "Updated Name"})

      assert updated.name == "Updated Name"
    end

    test "updates credential config with encryption", %{org: org} do
      credential = insert(:credential, organization: org)

      new_config = %{"api_key" => "sk-updated-key"}
      assert {:ok, updated} = Credentials.update_credential(credential, %{config: new_config})

      assert {:ok, decrypted} = Credentials.get_config(updated)
      assert decrypted == new_config
    end
  end

  describe "delete_credential/1" do
    test "deletes credential", %{org: org} do
      credential = insert(:credential, organization: org)

      assert {:ok, _deleted} = Credentials.delete_credential(credential)

      assert_raise Ecto.NoResultsError, fn ->
        Credentials.get_credential!(credential.id)
      end
    end
  end

  describe "change_credential/2" do
    test "returns changeset", %{org: org} do
      credential = insert(:credential, organization: org)

      assert %Ecto.Changeset{} = Credentials.change_credential(credential)
    end

    test "returns changeset with attrs", %{org: org} do
      credential = insert(:credential, organization: org)

      changeset = Credentials.change_credential(credential, %{name: "Changed"})

      assert changeset.changes.name == "Changed"
    end
  end

  describe "get_config/1" do
    test "returns decrypted config for valid credential", %{org: org} do
      {:ok, credential} =
        Credentials.create_credential(org, %{
          name: "Config Test",
          provider: "openai",
          config: %{"api_key" => "sk-secret"}
        })

      assert {:ok, %{"api_key" => "sk-secret"}} = Credentials.get_config(credential)
    end

    test "returns error for nil config" do
      credential = %Credential{config: nil}

      assert {:error, :no_config} = Credentials.get_config(credential)
    end

    test "returns error for non-binary, non-nil config" do
      credential = %Credential{config: 123}

      assert {:error, :invalid_credential} = Credentials.get_config(credential)
    end

    test "returns error for non-credential struct" do
      assert {:error, :invalid_credential} = Credentials.get_config("not a credential")
    end
  end

  describe "get_config!/1" do
    test "returns decrypted config map", %{org: org} do
      {:ok, credential} =
        Credentials.create_credential(org, %{
          name: "Config Bang Test",
          provider: "openai",
          config: %{"api_key" => "sk-bang-test"}
        })

      assert %{"api_key" => "sk-bang-test"} = Credentials.get_config!(credential)
    end

    test "raises on invalid credential" do
      assert_raise Agentic.CredentialError, fn ->
        Credentials.get_config!(%Credential{config: nil})
      end
    end
  end

  describe "get_config_value/2" do
    test "returns specific key from config", %{org: org} do
      {:ok, credential} =
        Credentials.create_credential(org, %{
          name: "Value Test",
          provider: "openai",
          config: %{"api_key" => "sk-value-test", "org_id" => "org-456"}
        })

      assert "sk-value-test" = Credentials.get_config_value(credential, "api_key")
      assert "org-456" = Credentials.get_config_value(credential, "org_id")
    end

    test "returns nil for missing key", %{org: org} do
      {:ok, credential} =
        Credentials.create_credential(org, %{
          name: "Missing Key Test",
          provider: "openai",
          config: %{"api_key" => "sk-test"}
        })

      assert Credentials.get_config_value(credential, "nonexistent") == nil
    end

    test "returns nil when config cannot be decrypted" do
      credential = %Credential{config: nil}

      assert Credentials.get_config_value(credential, "api_key") == nil
    end
  end

  describe "validate_stripe_credentials/1" do
    test "returns error when config is not a map" do
      assert {:error, [{"config", "must be a map"}]} =
               Credentials.validate_stripe_credentials("not a map")
    end

    test "returns error when test_secret_key is missing" do
      assert {:error, errors} = Credentials.validate_stripe_credentials(%{})

      assert {"test_secret_key", "is required"} in errors
    end

    test "returns error when test_secret_key is empty" do
      assert {:error, errors} =
               Credentials.validate_stripe_credentials(%{"test_secret_key" => ""})

      assert {"test_secret_key", "is required"} in errors
    end

    test "returns error when test_secret_key has wrong prefix" do
      assert {:error, errors} =
               Credentials.validate_stripe_credentials(%{"test_secret_key" => "wrong_prefix"})

      assert {"test_secret_key", "must start with sk_test_"} in errors
    end

    test "returns error when live_secret_key has wrong prefix" do
      # This will also fail on test key validation but we check live key error
      assert {:error, errors} =
               Credentials.validate_stripe_credentials(%{
                 "test_secret_key" => "wrong",
                 "live_secret_key" => "wrong_live"
               })

      assert {"live_secret_key", "must start with sk_live_"} in errors
    end

    test "returns error when test_secret_key is not a string" do
      assert {:error, errors} =
               Credentials.validate_stripe_credentials(%{"test_secret_key" => 123})

      assert {"test_secret_key", "must be a string"} in errors
    end

    test "returns error when live_secret_key is not a string" do
      assert {:error, errors} =
               Credentials.validate_stripe_credentials(%{
                 "test_secret_key" => "wrong",
                 "live_secret_key" => 123
               })

      assert {"live_secret_key", "must be a string"} in errors
    end

    test "ignores nil live_secret_key" do
      # Will still fail on test_secret_key prefix, but no live_secret_key error
      assert {:error, errors} =
               Credentials.validate_stripe_credentials(%{
                 "test_secret_key" => "wrong",
                 "live_secret_key" => nil
               })

      refute Enum.any?(errors, fn {field, _} -> field == "live_secret_key" end)
    end

    test "ignores empty live_secret_key" do
      assert {:error, errors} =
               Credentials.validate_stripe_credentials(%{
                 "test_secret_key" => "wrong",
                 "live_secret_key" => ""
               })

      refute Enum.any?(errors, fn {field, _} -> field == "live_secret_key" end)
    end
  end
end
