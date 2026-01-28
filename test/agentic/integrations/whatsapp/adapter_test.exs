defmodule Agentic.Integrations.WhatsApp.AdapterTest do
  # async: false because Bypass tests modify global :agentic config
  use ExUnit.Case, async: false

  alias Agentic.Integrations.WhatsApp.Adapter

  describe "verify_webhook/2" do
    test "verifies valid challenge request" do
      params = %{
        "hub.mode" => "subscribe",
        "hub.verify_token" => "test-token",
        "hub.challenge" => "challenge_abc123"
      }

      assert {:ok, "challenge_abc123"} = Adapter.verify_webhook(params, "test-token")
    end

    test "rejects when verify token does not match" do
      params = %{
        "hub.mode" => "subscribe",
        "hub.verify_token" => "wrong-token",
        "hub.challenge" => "challenge_abc123"
      }

      assert {:error, :invalid_token} = Adapter.verify_webhook(params, "correct-token")
    end

    test "rejects when mode is not subscribe" do
      params = %{
        "hub.mode" => "unsubscribe",
        "hub.verify_token" => "test-token",
        "hub.challenge" => "challenge"
      }

      assert {:error, :invalid_token} = Adapter.verify_webhook(params, "test-token")
    end

    test "rejects when mode is missing" do
      params = %{
        "hub.verify_token" => "test-token",
        "hub.challenge" => "challenge"
      }

      assert {:error, :invalid_token} = Adapter.verify_webhook(params, "test-token")
    end
  end

  describe "parse_webhook/1" do
    test "parses incoming text message event" do
      payload = %{
        "entry" => [
          %{
            "changes" => [
              %{
                "value" => %{
                  "messages" => [
                    %{
                      "from" => "15551234567",
                      "text" => %{"body" => "Hello there"},
                      "type" => "text",
                      "id" => "wamid.abc123",
                      "timestamp" => "1234567890"
                    }
                  ],
                  "contacts" => [%{"profile" => %{"name" => "John Doe"}}]
                }
              }
            ]
          }
        ]
      }

      assert {:ok, message} = Adapter.parse_webhook(payload)
      assert message.type == :message
      assert message.from == "15551234567"
      assert message.message_id == "wamid.abc123"
      assert message.message_type == "text"
      assert message.contact_name == "John Doe"
      assert message.content == %{type: :text, text: "Hello there"}
    end

    test "parses status update event" do
      payload = %{
        "entry" => [
          %{
            "changes" => [
              %{
                "value" => %{
                  "statuses" => [
                    %{
                      "id" => "wamid.status123",
                      "status" => "delivered",
                      "recipient_id" => "15551234567",
                      "timestamp" => "1234567890"
                    }
                  ]
                }
              }
            ]
          }
        ]
      }

      assert {:ok, status} = Adapter.parse_webhook(payload)
      assert status.type == :status
      assert status.status == "delivered"
      assert status.recipient == "15551234567"
      assert status.message_id == "wamid.status123"
    end

    test "parses interactive button reply message" do
      payload = %{
        "entry" => [
          %{
            "changes" => [
              %{
                "value" => %{
                  "messages" => [
                    %{
                      "from" => "15551234567",
                      "type" => "interactive",
                      "id" => "wamid.interactive123",
                      "timestamp" => "1234567890",
                      "interactive" => %{
                        "button_reply" => %{
                          "id" => "btn_yes",
                          "title" => "Yes"
                        }
                      }
                    }
                  ],
                  "contacts" => [%{"profile" => %{"name" => "Jane"}}]
                }
              }
            ]
          }
        ]
      }

      assert {:ok, message} = Adapter.parse_webhook(payload)
      assert message.type == :message
      assert message.content.type == :button_reply
      assert message.content.button_id == "btn_yes"
      assert message.content.button_title == "Yes"
    end

    test "parses image message" do
      payload = %{
        "entry" => [
          %{
            "changes" => [
              %{
                "value" => %{
                  "messages" => [
                    %{
                      "from" => "15551234567",
                      "type" => "image",
                      "id" => "wamid.img123",
                      "timestamp" => "1234567890",
                      "image" => %{
                        "id" => "media_id_123",
                        "mime_type" => "image/jpeg",
                        "caption" => "Check this out"
                      }
                    }
                  ],
                  "contacts" => [%{"profile" => %{"name" => "Bob"}}]
                }
              }
            ]
          }
        ]
      }

      assert {:ok, message} = Adapter.parse_webhook(payload)
      assert message.content.type == :image
      assert message.content.media_id == "media_id_123"
      assert message.content.caption == "Check this out"
    end

    test "returns error for malformed payload" do
      assert {:error, :invalid_payload} = Adapter.parse_webhook(%{})
      assert {:error, :invalid_payload} = Adapter.parse_webhook(%{"entry" => []})
      assert {:error, :invalid_payload} = Adapter.parse_webhook(%{"entry" => [%{}]})
    end

    test "returns error for unknown webhook type (no messages or statuses)" do
      payload = %{
        "entry" => [
          %{
            "changes" => [
              %{
                "value" => %{
                  "metadata" => %{"phone_number_id" => "123"}
                }
              }
            ]
          }
        ]
      }

      assert {:error, :unknown_webhook_type} = Adapter.parse_webhook(payload)
    end

    test "parses message without contacts" do
      payload = %{
        "entry" => [
          %{
            "changes" => [
              %{
                "value" => %{
                  "messages" => [
                    %{
                      "from" => "15551234567",
                      "text" => %{"body" => "Hi"},
                      "type" => "text",
                      "id" => "wamid.nocontact",
                      "timestamp" => "1234567890"
                    }
                  ]
                }
              }
            ]
          }
        ]
      }

      assert {:ok, message} = Adapter.parse_webhook(payload)
      assert message.type == :message
      assert message.contact_name == nil
    end

    test "parses document message" do
      payload = %{
        "entry" => [
          %{
            "changes" => [
              %{
                "value" => %{
                  "messages" => [
                    %{
                      "from" => "15551234567",
                      "type" => "document",
                      "id" => "wamid.doc123",
                      "timestamp" => "1234567890",
                      "document" => %{
                        "id" => "doc_media_id",
                        "mime_type" => "application/pdf",
                        "filename" => "report.pdf"
                      }
                    }
                  ],
                  "contacts" => [%{"profile" => %{"name" => "Alice"}}]
                }
              }
            ]
          }
        ]
      }

      assert {:ok, message} = Adapter.parse_webhook(payload)
      assert message.content.type == :document
      assert message.content.filename == "report.pdf"
    end

    test "parses audio message" do
      payload = %{
        "entry" => [
          %{
            "changes" => [
              %{
                "value" => %{
                  "messages" => [
                    %{
                      "from" => "15551234567",
                      "type" => "audio",
                      "id" => "wamid.audio123",
                      "timestamp" => "1234567890",
                      "audio" => %{
                        "id" => "audio_media_id",
                        "mime_type" => "audio/ogg; codecs=opus"
                      }
                    }
                  ],
                  "contacts" => [%{"profile" => %{"name" => "Charlie"}}]
                }
              }
            ]
          }
        ]
      }

      assert {:ok, message} = Adapter.parse_webhook(payload)
      assert message.content.type == :audio
      assert message.content.media_id == "audio_media_id"
    end
  end

  # Bypass tests for HTTP functions
  describe "send_text_message/3 with Bypass" do
    setup do
      bypass = Bypass.open()
      original_url = Application.get_env(:agentic, :whatsapp_api_url)
      Application.put_env(:agentic, :whatsapp_api_url, "http://localhost:#{bypass.port}")

      on_exit(fn ->
        if original_url do
          Application.put_env(:agentic, :whatsapp_api_url, original_url)
        else
          Application.delete_env(:agentic, :whatsapp_api_url)
        end
      end)

      config = %{
        "phone_number_id" => "123456789",
        "access_token" => "test_access_token"
      }

      {:ok, bypass: bypass, config: config}
    end

    test "sends message successfully", %{bypass: bypass, config: config} do
      Bypass.expect_once(bypass, "POST", "/123456789/messages", fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        decoded = Jason.decode!(body)

        assert decoded["messaging_product"] == "whatsapp"
        assert decoded["to"] == "+14155551234"
        assert decoded["text"]["body"] == "Hello, World!"

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(200, Jason.encode!(%{"messages" => [%{"id" => "wamid.123"}]}))
      end)

      assert {:ok, %{"messages" => [%{"id" => "wamid.123"}]}} =
               Adapter.send_text_message(config, "+14155551234", "Hello, World!")
    end

    test "returns error on API failure", %{bypass: bypass, config: config} do
      Bypass.expect_once(bypass, "POST", "/123456789/messages", fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(400, Jason.encode!(%{"error" => %{"message" => "Invalid recipient"}}))
      end)

      assert {:error, {:api_error, 400, _}} =
               Adapter.send_text_message(config, "invalid", "Hello")
    end
  end

  describe "send_template_message/5 with Bypass" do
    setup do
      bypass = Bypass.open()
      original_url = Application.get_env(:agentic, :whatsapp_api_url)
      Application.put_env(:agentic, :whatsapp_api_url, "http://localhost:#{bypass.port}")

      on_exit(fn ->
        if original_url do
          Application.put_env(:agentic, :whatsapp_api_url, original_url)
        else
          Application.delete_env(:agentic, :whatsapp_api_url)
        end
      end)

      config = %{
        "phone_number_id" => "123456789",
        "access_token" => "test_access_token"
      }

      {:ok, bypass: bypass, config: config}
    end

    test "sends template message successfully", %{bypass: bypass, config: config} do
      Bypass.expect_once(bypass, "POST", "/123456789/messages", fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        decoded = Jason.decode!(body)

        assert decoded["type"] == "template"
        assert decoded["template"]["name"] == "welcome"
        assert decoded["template"]["language"]["code"] == "en"

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(200, Jason.encode!(%{"messages" => [%{"id" => "wamid.456"}]}))
      end)

      assert {:ok, _} = Adapter.send_template_message(config, "+14155551234", "welcome", "en", [])
    end
  end

  describe "send_button_message/4 with Bypass" do
    setup do
      bypass = Bypass.open()
      original_url = Application.get_env(:agentic, :whatsapp_api_url)
      Application.put_env(:agentic, :whatsapp_api_url, "http://localhost:#{bypass.port}")

      on_exit(fn ->
        if original_url do
          Application.put_env(:agentic, :whatsapp_api_url, original_url)
        else
          Application.delete_env(:agentic, :whatsapp_api_url)
        end
      end)

      config = %{
        "phone_number_id" => "123456789",
        "access_token" => "test_access_token"
      }

      {:ok, bypass: bypass, config: config}
    end

    test "sends button message with formatted buttons", %{bypass: bypass, config: config} do
      Bypass.expect_once(bypass, "POST", "/123456789/messages", fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        decoded = Jason.decode!(body)

        assert decoded["type"] == "interactive"
        assert decoded["interactive"]["type"] == "button"
        assert length(decoded["interactive"]["action"]["buttons"]) == 2

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(200, Jason.encode!(%{"messages" => [%{"id" => "wamid.789"}]}))
      end)

      buttons = [{"yes", "Yes"}, {"no", "No"}]
      assert {:ok, _} = Adapter.send_button_message(config, "+14155551234", "Choose one", buttons)
    end
  end

  describe "mark_as_read/2 with Bypass" do
    setup do
      bypass = Bypass.open()
      original_url = Application.get_env(:agentic, :whatsapp_api_url)
      Application.put_env(:agentic, :whatsapp_api_url, "http://localhost:#{bypass.port}")

      on_exit(fn ->
        if original_url do
          Application.put_env(:agentic, :whatsapp_api_url, original_url)
        else
          Application.delete_env(:agentic, :whatsapp_api_url)
        end
      end)

      config = %{
        "phone_number_id" => "123456789",
        "access_token" => "test_access_token"
      }

      {:ok, bypass: bypass, config: config}
    end

    test "marks message as read", %{bypass: bypass, config: config} do
      Bypass.expect_once(bypass, "POST", "/123456789/messages", fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        decoded = Jason.decode!(body)

        assert decoded["status"] == "read"
        assert decoded["message_id"] == "wamid.123"

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(200, Jason.encode!(%{"success" => true}))
      end)

      assert {:ok, _} = Adapter.mark_as_read(config, "wamid.123")
    end
  end

  describe "download_media/2 with Bypass" do
    setup do
      bypass = Bypass.open()
      original_url = Application.get_env(:agentic, :whatsapp_api_url)
      Application.put_env(:agentic, :whatsapp_api_url, "http://localhost:#{bypass.port}")

      on_exit(fn ->
        if original_url do
          Application.put_env(:agentic, :whatsapp_api_url, original_url)
        else
          Application.delete_env(:agentic, :whatsapp_api_url)
        end
      end)

      config = %{
        "access_token" => "test_access_token"
      }

      {:ok, bypass: bypass, config: config}
    end

    test "downloads media successfully", %{bypass: bypass, config: config} do
      # First request gets media URL
      Bypass.expect_once(bypass, "GET", "/media_id_123", fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(
          200,
          Jason.encode!(%{"url" => "http://localhost:#{bypass.port}/download/media"})
        )
      end)

      # Second request downloads actual media
      Bypass.expect_once(bypass, "GET", "/download/media", fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("image/jpeg")
        |> Plug.Conn.resp(200, "fake_image_binary_data")
      end)

      assert {:ok, "fake_image_binary_data"} = Adapter.download_media(config, "media_id_123")
    end

    test "returns error when media URL fetch fails", %{bypass: bypass, config: config} do
      Bypass.expect_once(bypass, "GET", "/media_id_404", fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.resp(404, Jason.encode!(%{"error" => "Media not found"}))
      end)

      assert {:error, {:api_error, 404, _}} = Adapter.download_media(config, "media_id_404")
    end
  end
end
