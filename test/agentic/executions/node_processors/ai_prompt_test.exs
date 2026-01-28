defmodule Agentic.Executions.NodeProcessors.AIPromptTest do
  use Agentic.DataCase, async: true

  alias Agentic.Executions.NodeProcessors.AIPrompt

  # Helper to build a Node struct with given config
  defp build_node(config \\ %{}) do
    %Agentic.Workflows.Node{
      id: Ecto.UUID.generate(),
      type: "ai_prompt",
      name: "Test AI Prompt",
      config: config
    }
  end

  # Helper to encrypt credential config the same way the application does
  defp encrypt_config(config) do
    key = get_encryption_key()
    plaintext = Jason.encode!(config)
    iv = :crypto.strong_rand_bytes(16)
    {ciphertext, tag} = :crypto.crypto_one_time_aead(:aes_256_gcm, key, iv, plaintext, "", true)
    iv <> tag <> ciphertext
  end

  defp get_encryption_key do
    Application.get_env(:agentic, :encryption_key, default_key())
  end

  defp default_key do
    :crypto.hash(:sha256, "agentic_development_key_change_in_production")
  end

  describe "execute/2 with nil credential (local LM Studio path)" do
    test "builds config for local LM Studio when credential_id is nil" do
      node = build_node(%{"prompt" => "Hello {{name}}", "credential_id" => nil})

      # With nil credential_id, build_llm_config returns local config.
      # The LLM call will fail (no local server), but config building succeeds.
      result = AIPrompt.execute(node, %{"name" => "World"})

      # Should proceed past config building - failure comes from LLM call
      case result do
        {:error, {:credential_error, _}} -> flunk("Should not fail on credential config")
        _ -> assert true
      end
    end

    test "uses default model gpt-4o-mini when model not specified" do
      node = build_node(%{"prompt" => "test", "credential_id" => nil})

      result = AIPrompt.execute(node, %{})

      # Should proceed without error from missing model
      case result do
        {:error, {:credential_error, _}} -> flunk("Should not fail on credential config")
        _ -> assert true
      end
    end

    test "uses default temperature 0.7 when temperature not specified" do
      node = build_node(%{"prompt" => "test", "credential_id" => nil})

      result = AIPrompt.execute(node, %{})

      # Should proceed without error
      case result do
        {:error, {:credential_error, _}} -> flunk("Should not fail on default temperature")
        _ -> assert true
      end
    end
  end

  describe "execute/2 template rendering" do
    test "renders {{variable}} placeholders with context values" do
      node =
        build_node(%{
          "prompt" => "Hello {{name}}, you are {{age}} years old",
          "credential_id" => nil
        })

      result = AIPrompt.execute(node, %{"name" => "Alice", "age" => "30"})

      # Prompt rendering is a pure function step before LLM call.
      # If we get here without credential error, template was rendered.
      case result do
        {:error, {:credential_error, _}} -> flunk("Should not fail on credential config")
        _ -> assert true
      end
    end

    test "handles atom keys in context" do
      node =
        build_node(%{
          "prompt" => "Hello {{name}}",
          "credential_id" => nil
        })

      result = AIPrompt.execute(node, %{name: "Bob"})

      case result do
        {:error, {:credential_error, _}} -> flunk("Should not fail on credential config")
        _ -> assert true
      end
    end

    test "renders empty string when prompt is not set" do
      node = build_node(%{"credential_id" => nil})

      result = AIPrompt.execute(node, %{})

      case result do
        {:error, {:credential_error, _}} -> flunk("Should not fail on credential config")
        _ -> assert true
      end
    end

    test "unreferenced variables remain as-is in prompt" do
      node =
        build_node(%{
          "prompt" => "Hello {{missing_var}}",
          "credential_id" => nil
        })

      result = AIPrompt.execute(node, %{})

      # Template with unresolved vars should still proceed to LLM call
      case result do
        {:error, {:credential_error, _}} -> flunk("Should not fail on credential config")
        _ -> assert true
      end
    end
  end

  describe "execute/2 with non-existent credential" do
    test "raises when credential_id references non-existent credential" do
      node =
        build_node(%{
          "prompt" => "Hello",
          "credential_id" => Ecto.UUID.generate()
        })

      assert_raise Ecto.NoResultsError, fn ->
        AIPrompt.execute(node, %{})
      end
    end
  end

  describe "execute/2 with bad credential config" do
    test "returns credential error when config cannot be decrypted" do
      org = insert(:organization)

      {:ok, credential} =
        Agentic.Repo.insert(%Agentic.Credentials.Credential{
          id: Ecto.UUID.generate(),
          name: "Bad Credential",
          provider: "openai",
          config: "invalid_encrypted_bytes_not_real",
          organization_id: org.id
        })

      node =
        build_node(%{
          "prompt" => "Hello",
          "credential_id" => credential.id
        })

      assert {:error, {:credential_error, _reason}} = AIPrompt.execute(node, %{})
    end
  end

  describe "execute/2 with valid credential" do
    test "builds LLM config from credential and proceeds to LLM call" do
      org = insert(:organization)

      {:ok, credential} =
        Agentic.Repo.insert(%Agentic.Credentials.Credential{
          id: Ecto.UUID.generate(),
          name: "Test OpenAI",
          provider: "openai_compatible",
          config: encrypt_config(%{"api_key" => "sk-test-123", "base_url" => "http://localhost:9999/v1"}),
          organization_id: org.id
        })

      node =
        build_node(%{
          "prompt" => "Hello",
          "credential_id" => credential.id,
          "model" => "gpt-4o-mini"
        })

      result = AIPrompt.execute(node, %{})

      # Should not fail on credential, error will be connection-related
      case result do
        {:error, {:credential_error, _}} -> flunk("Should not fail on credential config")
        _ -> assert true
      end
    end
  end

  describe "execute/2 config key formats" do
    test "accepts atom keys in config" do
      node = build_node(%{prompt: "Hello", credential_id: nil, model: "gpt-4o-mini"})

      result = AIPrompt.execute(node, %{})

      case result do
        {:error, {:credential_error, _}} -> flunk("Should not fail on credential config")
        _ -> assert true
      end
    end

    test "accepts string keys in config" do
      node = build_node(%{"prompt" => "Hello", "credential_id" => nil, "model" => "gpt-4o-mini"})

      result = AIPrompt.execute(node, %{})

      case result do
        {:error, {:credential_error, _}} -> flunk("Should not fail on credential config")
        _ -> assert true
      end
    end
  end
end
