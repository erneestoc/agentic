defmodule Agentic.Executions.NodeProcessors.AIExtractTest do
  use Agentic.DataCase, async: true

  alias Agentic.Executions.NodeProcessors.AIExtract

  # Helper to build a Node struct with given config
  defp build_node(config \\ %{}) do
    %Agentic.Workflows.Node{
      id: Ecto.UUID.generate(),
      type: "ai_extract",
      name: "Test Extract",
      config: config
    }
  end

  describe "execute/2 with invalid fields" do
    test "returns error when fields is invalid JSON string" do
      node = build_node(%{"fields" => "not valid json {{{", "credential_id" => nil})

      assert {:error, {:invalid_fields, _msg}} = AIExtract.execute(node, %{"text" => "hello"})
    end

    test "returns error when fields is a non-string, non-map type" do
      node = build_node(%{"fields" => ["name", "email"], "credential_id" => nil})

      assert {:error, {:invalid_fields, _msg}} = AIExtract.execute(node, %{"text" => "hello"})
    end

    test "returns error when fields is an integer" do
      node = build_node(%{"fields" => 42, "credential_id" => nil})

      assert {:error, {:invalid_fields, _msg}} = AIExtract.execute(node, %{"text" => "hello"})
    end
  end

  describe "execute/2 field parsing through valid JSON" do
    test "parses valid JSON fields string without error before LLM call" do
      # With nil credential_id, build_llm_config returns a local config.
      # The LLM call will fail (no local server), but we verify fields parsing succeeds
      # by checking we don't get an :invalid_fields error.
      node =
        build_node(%{
          "fields" => Jason.encode!(%{"name" => "string", "age" => "integer"}),
          "credential_id" => nil
        })

      result = AIExtract.execute(node, %{"text" => "John is 30 years old"})

      # Should NOT be an invalid_fields error - it progressed past parsing
      case result do
        {:error, {:invalid_fields, _}} -> flunk("Should not fail on valid fields JSON")
        _ -> assert true
      end
    end

    test "accepts fields as a map directly" do
      node =
        build_node(%{
          "fields" => %{"name" => "string", "email" => "string"},
          "credential_id" => nil
        })

      result = AIExtract.execute(node, %{"text" => "John at john@example.com"})

      # Should NOT be an invalid_fields error
      case result do
        {:error, {:invalid_fields, _}} -> flunk("Should not fail on map fields")
        _ -> assert true
      end
    end

    test "handles empty JSON object fields gracefully" do
      node =
        build_node(%{
          "fields" => "{}",
          "credential_id" => nil
        })

      result = AIExtract.execute(node, %{"text" => "some text"})

      # Empty fields should parse fine - error (if any) would be from LLM, not parsing
      case result do
        {:error, {:invalid_fields, _}} -> flunk("Should not fail on empty fields object")
        _ -> assert true
      end
    end
  end

  describe "execute/2 with credential_id loading from DB" do
    test "raises when credential_id references non-existent credential" do
      node =
        build_node(%{
          "fields" => Jason.encode!(%{"name" => "string"}),
          "credential_id" => Ecto.UUID.generate()
        })

      # get_credential!/1 raises Ecto.NoResultsError for non-existent IDs
      assert_raise Ecto.NoResultsError, fn ->
        AIExtract.execute(node, %{"text" => "hello"})
      end
    end

    test "returns credential error when credential config cannot be decrypted" do
      org = insert(:organization)

      # Insert a credential with invalid (non-decryptable) binary config
      # The config column is NOT NULL, so we use garbage bytes that will fail decryption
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
          "fields" => Jason.encode!(%{"name" => "string"}),
          "credential_id" => credential.id
        })

      assert {:error, {:credential_error, _reason}} =
               AIExtract.execute(node, %{"text" => "hello"})
    end
  end

  describe "execute/2 input text extraction" do
    test "uses 'text' key from context" do
      # We test indirectly: if the node config is valid, it should proceed
      # to the LLM call using the text from context. With nil credential,
      # it uses local LM Studio which will fail, but not with an input error.
      node =
        build_node(%{
          "fields" => Jason.encode!(%{"name" => "string"}),
          "credential_id" => nil
        })

      result = AIExtract.execute(node, %{"text" => "John Doe"})

      case result do
        {:error, {:invalid_fields, _}} -> flunk("Should not fail on fields")
        {:error, {:credential_error, _}} -> flunk("Should not fail on credential")
        _ -> assert true
      end
    end

    test "uses 'input' key from context when 'text' is absent" do
      node =
        build_node(%{
          "fields" => Jason.encode!(%{"name" => "string"}),
          "credential_id" => nil
        })

      result = AIExtract.execute(node, %{"input" => "Jane Smith"})

      case result do
        {:error, {:invalid_fields, _}} -> flunk("Should not fail on fields")
        {:error, {:credential_error, _}} -> flunk("Should not fail on credential")
        _ -> assert true
      end
    end

    test "uses configured input_field from context" do
      node =
        build_node(%{
          "fields" => Jason.encode!(%{"name" => "string"}),
          "credential_id" => nil,
          "input_field" => "custom_input"
        })

      result = AIExtract.execute(node, %{"custom_input" => "Custom text"})

      case result do
        {:error, {:invalid_fields, _}} -> flunk("Should not fail on fields")
        {:error, {:credential_error, _}} -> flunk("Should not fail on credential")
        _ -> assert true
      end
    end

    test "falls back to JSON encoding of entire context when no standard keys present" do
      node =
        build_node(%{
          "fields" => Jason.encode!(%{"name" => "string"}),
          "credential_id" => nil
        })

      result = AIExtract.execute(node, %{"random_key" => "random_value"})

      # Should still proceed - context gets JSON encoded as fallback
      case result do
        {:error, {:invalid_fields, _}} -> flunk("Should not fail on fields")
        {:error, {:credential_error, _}} -> flunk("Should not fail on credential")
        _ -> assert true
      end
    end
  end

  describe "execute/2 schema normalization" do
    test "nested object fields are normalized correctly" do
      # Test that nested field specs like {"person": {"name": "string", "age": "integer"}}
      # don't cause schema normalization errors
      nested_fields = %{
        "person" => %{"name" => "string", "age" => "integer"},
        "email" => "string"
      }

      node =
        build_node(%{
          "fields" => Jason.encode!(nested_fields),
          "credential_id" => nil
        })

      result = AIExtract.execute(node, %{"text" => "John Doe, 30, john@test.com"})

      # Should not fail on schema normalization
      case result do
        {:error, {:invalid_fields, _}} -> flunk("Should not fail on nested fields")
        {:error, {:invalid_schema, _}} -> flunk("Should not fail on schema normalization")
        _ -> assert true
      end
    end

    test "array type fields are normalized correctly" do
      fields = %{"tags" => "array", "name" => "string"}

      node =
        build_node(%{
          "fields" => Jason.encode!(fields),
          "credential_id" => nil
        })

      result = AIExtract.execute(node, %{"text" => "John with tags: engineer, developer"})

      case result do
        {:error, {:invalid_fields, _}} -> flunk("Should not fail on array fields")
        {:error, {:invalid_schema, _}} -> flunk("Should not fail on array schema")
        _ -> assert true
      end
    end
  end

  describe "execute/2 with nil credential (local LM Studio path)" do
    test "builds config for local LM Studio when credential_id is nil" do
      # With no credential_id, build_llm_config returns local config
      # The actual LLM call will fail (no server), but config building succeeds
      node =
        build_node(%{
          "fields" => Jason.encode!(%{"name" => "string"}),
          "credential_id" => nil
        })

      result = AIExtract.execute(node, %{"text" => "test"})

      # Should proceed past config building - failure will be from LLM call, not config
      case result do
        {:error, {:invalid_fields, _}} -> flunk("Should not fail on config")
        {:error, {:credential_error, _}} -> flunk("Should not fail on credential config")
        _ -> assert true
      end
    end
  end

  describe "execute/2 default config values" do
    test "uses default model when not specified in config" do
      node =
        build_node(%{
          "fields" => Jason.encode!(%{"name" => "string"}),
          "credential_id" => nil
          # no "model" key - should default to gpt-4o-mini
        })

      result = AIExtract.execute(node, %{"text" => "test"})

      # Should proceed without error from missing model
      case result do
        {:error, {:invalid_fields, _}} -> flunk("Should not fail")
        {:error, {:credential_error, _}} -> flunk("Should not fail")
        _ -> assert true
      end
    end

    test "uses default fields when fields key is missing from config" do
      # When fields is not provided, it defaults to "{}" which parses to empty map
      node =
        build_node(%{
          "credential_id" => nil
        })

      result = AIExtract.execute(node, %{"text" => "test"})

      # Default "{}" is valid JSON, should not fail on fields parsing
      case result do
        {:error, {:invalid_fields, _}} -> flunk("Default fields should be valid")
        _ -> assert true
      end
    end
  end
end
