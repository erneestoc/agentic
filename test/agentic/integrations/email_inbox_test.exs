defmodule Agentic.Integrations.EmailInboxTest do
  use Agentic.DataCase, async: true

  alias Agentic.Integrations.EmailInbox
  import Agentic.Factory

  describe "changeset/2" do
    test "valid changeset with required fields" do
      integration = insert(:integration)

      changeset =
        EmailInbox.changeset(%EmailInbox{}, %{
          email_address: "inbox@example.com",
          integration_id: integration.id
        })

      assert changeset.valid?
    end

    test "invalid without email_address" do
      integration = insert(:integration)

      changeset =
        EmailInbox.changeset(%EmailInbox{}, %{
          integration_id: integration.id
        })

      refute changeset.valid?
      assert %{email_address: ["can't be blank"]} = errors_on(changeset)
    end

    test "invalid without integration_id" do
      changeset =
        EmailInbox.changeset(%EmailInbox{}, %{
          email_address: "inbox@example.com"
        })

      refute changeset.valid?
      assert %{integration_id: ["can't be blank"]} = errors_on(changeset)
    end

    test "validates email format" do
      integration = insert(:integration)

      changeset =
        EmailInbox.changeset(%EmailInbox{}, %{
          email_address: "not-an-email",
          integration_id: integration.id
        })

      refute changeset.valid?
      assert %{email_address: ["has invalid format"]} = errors_on(changeset)
    end

    test "accepts optional fields" do
      integration = insert(:integration)

      changeset =
        EmailInbox.changeset(%EmailInbox{}, %{
          email_address: "inbox@example.com",
          integration_id: integration.id,
          imap_host: "imap.example.com",
          imap_port: 993,
          imap_username: "user@example.com",
          last_uid: 42,
          polling_enabled: false
        })

      assert changeset.valid?
    end
  end

  describe "password_changeset/2" do
    test "encrypts the password" do
      inbox = %EmailInbox{}
      changeset = EmailInbox.password_changeset(inbox, "my-secret-password")

      assert changeset.changes[:imap_password_encrypted] != nil
      assert is_binary(changeset.changes[:imap_password_encrypted])
    end
  end

  describe "decrypt_password/1" do
    test "decrypts a previously encrypted password" do
      inbox = %EmailInbox{}
      changeset = EmailInbox.password_changeset(inbox, "my-secret-password")
      encrypted = changeset.changes[:imap_password_encrypted]

      inbox_with_password = %EmailInbox{imap_password_encrypted: encrypted}
      assert {:ok, "my-secret-password"} = EmailInbox.decrypt_password(inbox_with_password)
    end

    test "returns error for nil password" do
      assert {:error, :no_password} = EmailInbox.decrypt_password(%EmailInbox{})
    end

    test "returns error for corrupted data" do
      inbox = %EmailInbox{imap_password_encrypted: "short"}
      assert {:error, :decryption_failed} = EmailInbox.decrypt_password(inbox)
    end
  end
end
