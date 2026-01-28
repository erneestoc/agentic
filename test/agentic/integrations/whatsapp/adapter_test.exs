defmodule Agentic.Integrations.WhatsApp.AdapterTest do
  use ExUnit.Case, async: true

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
end
