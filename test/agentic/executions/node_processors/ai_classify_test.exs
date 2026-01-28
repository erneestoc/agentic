defmodule Agentic.Executions.NodeProcessors.AIClassifyTest do
  use Agentic.DataCase, async: true

  alias Agentic.Executions.NodeProcessors.AIClassify

  # Helper to build a Node struct with given config
  defp build_node(config \\ %{}) do
    %Agentic.Workflows.Node{
      id: Ecto.UUID.generate(),
      type: "ai_classify",
      name: "Test AI Classify",
      config: config
    }
  end

  describe "execute/2 with no categories" do
    test "returns error when categories list is empty" do
      node = build_node(%{"categories" => [], "credential_id" => nil})

      assert {:error, :no_categories_defined} = AIClassify.execute(node, %{"text" => "hello"})
    end

    test "returns error when categories is not provided" do
      node = build_node(%{"credential_id" => nil})

      assert {:error, :no_categories_defined} = AIClassify.execute(node, %{"text" => "hello"})
    end
  end

  describe "execute/2 input text extraction" do
    test "returns error when no input text is found in context" do
      node =
        build_node(%{
          "categories" => ["positive", "negative"],
          "credential_id" => nil
        })

      assert {:error, :no_input_text} = AIClassify.execute(node, %{})
    end

    test "uses 'text' key from context" do
      node =
        build_node(%{
          "categories" => ["positive", "negative"],
          "credential_id" => nil
        })

      result = AIClassify.execute(node, %{"text" => "I love this product"})

      # Should not be an input error - it should proceed past text extraction
      case result do
        {:error, :no_input_text} -> flunk("Should find text in context")
        {:error, :no_categories_defined} -> flunk("Should have categories")
        _ -> assert true
      end
    end

    test "uses :text atom key from context" do
      node =
        build_node(%{
          "categories" => ["positive", "negative"],
          "credential_id" => nil
        })

      result = AIClassify.execute(node, %{text: "I love this product"})

      case result do
        {:error, :no_input_text} -> flunk("Should find text in context")
        _ -> assert true
      end
    end

    test "uses 'input' key from context when 'text' is absent" do
      node =
        build_node(%{
          "categories" => ["positive", "negative"],
          "credential_id" => nil
        })

      result = AIClassify.execute(node, %{"input" => "I love this product"})

      case result do
        {:error, :no_input_text} -> flunk("Should find input in context")
        _ -> assert true
      end
    end

    test "uses :input atom key from context" do
      node =
        build_node(%{
          "categories" => ["positive", "negative"],
          "credential_id" => nil
        })

      result = AIClassify.execute(node, %{input: "I love this product"})

      case result do
        {:error, :no_input_text} -> flunk("Should find input in context")
        _ -> assert true
      end
    end

    test "uses configured input_field from context" do
      node =
        build_node(%{
          "categories" => ["positive", "negative"],
          "credential_id" => nil,
          "input_field" => "custom_text"
        })

      result = AIClassify.execute(node, %{"custom_text" => "I love this product"})

      case result do
        {:error, :no_input_text} -> flunk("Should find custom field in context")
        _ -> assert true
      end
    end

    test "converts non-string input to string" do
      node =
        build_node(%{
          "categories" => ["positive", "negative"],
          "credential_id" => nil
        })

      result = AIClassify.execute(node, %{"text" => 42})

      case result do
        {:error, :no_input_text} -> flunk("Should convert number to string")
        _ -> assert true
      end
    end
  end

  describe "execute/2 with nil credential (local LM Studio path)" do
    test "proceeds past config building with nil credential" do
      node =
        build_node(%{
          "categories" => ["positive", "negative"],
          "credential_id" => nil
        })

      result = AIClassify.execute(node, %{"text" => "Great product!"})

      # Should proceed past config building - failure comes from LLM call or retry
      case result do
        {:error, {:credential_error, _}} -> flunk("Should not fail on credential config")
        {:error, :no_categories_defined} -> flunk("Should have categories")
        {:error, :no_input_text} -> flunk("Should have input text")
        _ -> assert true
      end
    end
  end

  describe "execute/2 with non-existent credential" do
    test "raises when credential_id references non-existent credential" do
      node =
        build_node(%{
          "categories" => ["positive", "negative"],
          "credential_id" => Ecto.UUID.generate()
        })

      assert_raise Ecto.NoResultsError, fn ->
        AIClassify.execute(node, %{"text" => "hello"})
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
          "categories" => ["positive", "negative"],
          "credential_id" => credential.id
        })

      assert {:error, {:credential_error, _reason}} =
               AIClassify.execute(node, %{"text" => "hello"})
    end
  end

  describe "execute/2 config key formats" do
    test "accepts atom keys for categories" do
      node = build_node(%{categories: ["a", "b"], credential_id: nil})

      result = AIClassify.execute(node, %{"text" => "test"})

      case result do
        {:error, :no_categories_defined} -> flunk("Should find categories with atom keys")
        _ -> assert true
      end
    end

    test "uses default model when not specified" do
      node =
        build_node(%{
          "categories" => ["a", "b"],
          "credential_id" => nil
        })

      result = AIClassify.execute(node, %{"text" => "test"})

      # Should proceed without error from missing model
      case result do
        {:error, {:credential_error, _}} -> flunk("Should not fail on default model")
        _ -> assert true
      end
    end

    test "accepts multi_label option" do
      node =
        build_node(%{
          "categories" => ["a", "b", "c"],
          "credential_id" => nil,
          "multi_label" => true
        })

      result = AIClassify.execute(node, %{"text" => "test"})

      case result do
        {:error, :no_categories_defined} -> flunk("Should have categories")
        {:error, :no_input_text} -> flunk("Should have input text")
        _ -> assert true
      end
    end
  end
end
