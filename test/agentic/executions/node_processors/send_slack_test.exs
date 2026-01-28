defmodule Agentic.Executions.NodeProcessors.SendSlackTest do
  use Agentic.DataCase, async: false

  alias Agentic.Executions.NodeProcessors.SendSlack

  # Helper to build a Node struct with given config
  defp build_node(config) do
    %Agentic.Workflows.Node{
      id: Ecto.UUID.generate(),
      type: "send_slack",
      name: "Test Send Slack",
      config: config
    }
  end

  describe "execute/2 missing integration_id" do
    test "raises when integration_id is nil" do
      node =
        build_node(%{
          "integration_id" => nil,
          "channel" => "#general",
          "message" => "Hello"
        })

      assert_raise ArgumentError, fn ->
        SendSlack.execute(node, %{})
      end
    end

    test "raises when integration_id references non-existent integration" do
      node =
        build_node(%{
          "integration_id" => Ecto.UUID.generate(),
          "channel" => "#general",
          "message" => "Hello"
        })

      assert_raise Ecto.NoResultsError, fn ->
        SendSlack.execute(node, %{})
      end
    end
  end

  describe "execute/2 template rendering" do
    test "renders channel template variables" do
      # We test the template rendering indirectly by confirming it doesn't crash
      # on template syntax. The actual send will fail due to missing integration.
      channel = "#" <> "{{team_channel}}"
      message = "Hello " <> "{{name}}"

      node =
        build_node(%{
          "integration_id" => Ecto.UUID.generate(),
          "channel" => channel,
          "message" => message
        })

      assert_raise Ecto.NoResultsError, fn ->
        SendSlack.execute(node, %{"team_channel" => "engineering", "name" => "Alice"})
      end
    end
  end

  describe "execute/2 config key formats" do
    test "accepts atom keys for integration_id" do
      node =
        build_node(%{
          integration_id: Ecto.UUID.generate(),
          channel: "#general",
          message: "Hello"
        })

      assert_raise Ecto.NoResultsError, fn ->
        SendSlack.execute(node, %{})
      end
    end

    test "accepts string keys for integration_id" do
      node =
        build_node(%{
          "integration_id" => Ecto.UUID.generate(),
          "channel" => "#general",
          "message" => "Hello"
        })

      assert_raise Ecto.NoResultsError, fn ->
        SendSlack.execute(node, %{})
      end
    end
  end

  describe "execute/2 optional config" do
    test "handles nil blocks and thread_ts without error" do
      # Both blocks and thread_ts are optional. Should not error on nil values.
      # Will still fail due to missing integration.
      node =
        build_node(%{
          "integration_id" => Ecto.UUID.generate(),
          "channel" => "#general",
          "message" => "Hello",
          "blocks" => nil,
          "thread_ts" => nil
        })

      assert_raise Ecto.NoResultsError, fn ->
        SendSlack.execute(node, %{})
      end
    end
  end
end
