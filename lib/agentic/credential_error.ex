defmodule Agentic.CredentialError do
  @moduledoc """
  Exception raised when credential operations fail.

  This exception provides detailed error information for credential-related
  failures including decryption errors, missing configs, and invalid credentials.
  """

  defexception [:reason, :message]

  @type reason ::
          :decryption_failed
          | :no_config
          | :invalid_credential
          | {:decryption_failed, term()}

  @impl true
  def exception(opts) when is_list(opts) do
    reason = Keyword.get(opts, :reason, :unknown)
    message = Keyword.get(opts, :message) || message_for_reason(reason)
    %__MODULE__{reason: reason, message: message}
  end

  def exception(reason) do
    %__MODULE__{reason: reason, message: message_for_reason(reason)}
  end

  defp message_for_reason(:decryption_failed) do
    "Failed to decrypt credential configuration"
  end

  defp message_for_reason({:decryption_failed, detail}) do
    "Failed to decrypt credential configuration: #{inspect(detail)}"
  end

  defp message_for_reason(:no_config) do
    "Credential has no configuration"
  end

  defp message_for_reason(:invalid_credential) do
    "Invalid credential provided"
  end

  defp message_for_reason(reason) do
    "Credential error: #{inspect(reason)}"
  end
end
