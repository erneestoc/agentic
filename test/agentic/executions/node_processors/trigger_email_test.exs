defmodule Agentic.Executions.NodeProcessors.TriggerEmailTest do
  use ExUnit.Case, async: true

  alias Agentic.Executions.NodeProcessors.TriggerEmail

  defp build_node do
    %Agentic.Workflows.Node{
      id: Ecto.UUID.generate(),
      type: "trigger_email",
      name: "Test TriggerEmail",
      config: %{}
    }
  end

  describe "execute/2" do
    test "structures email data from context" do
      node = build_node()

      context = %{
        "from" => "sender@test.com",
        "to" => "recipient@test.com",
        "subject" => "Test Subject",
        "text" => "Plain text body",
        "html" => "<p>HTML body</p>",
        "attachments" => [%{"filename" => "doc.pdf"}],
        "headers" => "X-Custom: value"
      }

      assert {:ok, result} = TriggerEmail.execute(node, context)
      assert result.email.from == "sender@test.com"
      assert result.email.to == "recipient@test.com"
      assert result.email.subject == "Test Subject"
      assert result.email.body.text == "Plain text body"
      assert result.email.body.html == "<p>HTML body</p>"
      assert result.email.attachments == [%{"filename" => "doc.pdf"}]
      assert result.email.headers == "X-Custom: value"
      assert is_binary(result.email.received_at)
    end

    test "defaults missing fields to empty values" do
      node = build_node()
      context = %{}

      assert {:ok, result} = TriggerEmail.execute(node, context)
      assert result.email.from == ""
      assert result.email.to == ""
      assert result.email.subject == ""
      assert result.email.body.text == ""
      assert result.email.body.html == ""
      assert result.email.attachments == []
      assert result.email.headers == ""
    end
  end
end
