defmodule Agentic.CredentialErrorTest do
  use ExUnit.Case, async: true

  alias Agentic.CredentialError

  describe "exception/1" do
    test "creates exception from keyword list" do
      error = CredentialError.exception(reason: :decryption_failed)
      assert error.reason == :decryption_failed
      assert error.message == "Failed to decrypt credential configuration"
    end

    test "creates exception from keyword list with custom message" do
      error = CredentialError.exception(reason: :no_config, message: "Custom message")
      assert error.reason == :no_config
      assert error.message == "Custom message"
    end

    test "creates exception from reason atom" do
      error = CredentialError.exception(:no_config)
      assert error.reason == :no_config
      assert error.message == "Credential has no configuration"
    end

    test "handles decryption_failed tuple reason" do
      error = CredentialError.exception({:decryption_failed, :bad_key})
      assert error.reason == {:decryption_failed, :bad_key}
      assert error.message =~ "Failed to decrypt"
      assert error.message =~ "bad_key"
    end

    test "handles invalid_credential reason" do
      error = CredentialError.exception(:invalid_credential)
      assert error.reason == :invalid_credential
      assert error.message == "Invalid credential provided"
    end

    test "handles unknown reason" do
      error = CredentialError.exception(:something_else)
      assert error.reason == :something_else
      assert error.message =~ "Credential error"
    end
  end
end
