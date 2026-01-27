defmodule Agentic.Integrations.Stripe.Adapter do
  @moduledoc """
  Wraps Stripe API calls with per-credential API key injection.
  All operations use the credential's test or live key based on mode.
  """

  require Logger

  alias Agentic.Credentials

  # Currencies where the base unit has no minor unit (no cents).
  # For these currencies, amounts are already in the smallest unit.
  @zero_decimal_currencies ~w(
    bif clp djf gnf jpy kmf krw mga pyg rwf ugx vnd vuv xaf xof xpf
  )

  @doc """
  Creates a Stripe Payment Link with the given line items and options.

  ## Parameters

    - `credential` - A `%Credential{}` struct with encrypted Stripe config
    - `params` - Map with:
      - `:line_items` (required) - List of maps with "name", "price", "quantity",
        and optional "currency" (defaults to "usd")
      - `:metadata` - Optional map of key-value string pairs
      - `:success_url` - Optional redirect URL after successful payment
      - `:mode` - "test" or "live" (defaults to "test")

  ## Returns

    - `{:ok, %{url: url, id: id}}` on success
    - `{:error, message}` on failure
  """
  def create_payment_link(credential, params) do
    mode = Map.get(params, :mode, "test")

    with {:ok, config} <- Credentials.get_config(credential),
         {:ok, api_key} <- get_active_key(config, mode) do
      line_items = build_line_items(params[:line_items] || [])

      stripe_params =
        %{line_items: line_items}
        |> maybe_add_metadata(params[:metadata])
        |> maybe_add_success_url(params[:success_url])

      case Stripe.PaymentLink.create(stripe_params, api_key: api_key) do
        {:ok, %Stripe.PaymentLink{url: url, id: id}} ->
          {:ok, %{url: url, id: id}}

        {:error, %Stripe.Error{message: message}} ->
          Logger.warning("Stripe PaymentLink creation failed: #{message}")
          {:error, message}

        {:error, error} ->
          Logger.warning("Stripe PaymentLink creation failed: #{inspect(error)}")
          {:error, "unexpected error creating payment link"}
      end
    else
      {:error, :no_key_for_mode} ->
        {:error, "no #{mode} secret key configured"}

      {:error, reason} ->
        Logger.warning("Stripe adapter error: #{inspect(reason)}")
        {:error, "failed to retrieve Stripe credentials"}
    end
  end

  @doc """
  Looks up Stripe checkout sessions by customer email.

  ## Parameters

    - `credential` - A `%Credential{}` struct with encrypted Stripe config
    - `params` - Map with:
      - `:email` (required) - Customer email to search for
      - `:mode` - "test" or "live" (defaults to "test")
      - `:status` - Optional status filter (e.g., "complete")

  ## Returns

    - `{:ok, %{orders: [...], count: n, email: email}}` on success
    - `{:error, message}` on failure
  """
  def check_order_status(credential, params) do
    mode = Map.get(params, :mode, "test")

    with {:ok, config} <- Credentials.get_config(credential),
         {:ok, api_key} <- get_active_key(config, mode) do
      email = params[:email]

      search_params =
        %{customer_details: %{email: email}, limit: 5}
        |> maybe_add_status(params[:status])

      case Stripe.Checkout.Session.list(search_params, api_key: api_key) do
        {:ok, %{data: sessions}} ->
          results =
            Enum.map(sessions, fn session ->
              %{
                session_id: session.id,
                payment_status: session.payment_status,
                amount_total: session.amount_total,
                currency: session.currency,
                status: session.status,
                created: session.created,
                customer_email: session.customer_email
              }
            end)

          {:ok, %{orders: results, count: length(results), email: email}}

        {:error, %Stripe.Error{message: message}} ->
          Logger.warning("Stripe checkout session lookup failed: #{message}")
          {:error, message}

        {:error, error} ->
          Logger.warning("Stripe checkout session lookup failed: #{inspect(error)}")
          {:error, "unexpected error looking up order status"}
      end
    else
      {:error, :no_key_for_mode} ->
        {:error, "no #{mode} secret key configured"}

      {:error, reason} ->
        Logger.warning("Stripe adapter error: #{inspect(reason)}")
        {:error, "failed to retrieve Stripe credentials"}
    end
  end

  @doc """
  Validates a Stripe API key by calling the Balance API.

  Returns `:ok` if the key is valid, `{:error, message}` otherwise.
  """
  def validate_key(api_key) when is_binary(api_key) do
    case Stripe.Balance.retrieve(%{}, api_key: api_key) do
      {:ok, _balance} ->
        :ok

      {:error, %Stripe.Error{message: message}} ->
        {:error, message}

      {:error, _} ->
        {:error, "could not verify key"}
    end
  end

  @doc """
  Converts application-format line items to Stripe API format.

  Each item should be a string-keyed map with "name", "price", "quantity",
  and optional "currency" (defaults to "usd").

  Handles zero-decimal currencies (JPY, KRW, etc.) by skipping the x100 conversion.

  ## Examples

      iex> Adapter.build_stripe_line_items([%{"name" => "Widget", "price" => 29.99, "quantity" => 2}], "usd")
      [%{quantity: 2, price_data: %{currency: "usd", unit_amount: 2999, product_data: %{name: "Widget"}}}]
  """
  def build_stripe_line_items(items, _currency \\ "usd") do
    build_line_items(items)
  end

  @doc """
  Builds the full Stripe PaymentLink.create params map from application params.

  Applies metadata and success_url transformations.
  """
  def build_stripe_params(params) do
    line_items = build_line_items(params[:line_items] || [])

    %{line_items: line_items}
    |> maybe_add_metadata(params[:metadata])
    |> maybe_add_success_url(params[:success_url])
  end

  # Private helpers

  defp get_active_key(config, "test") do
    case config["test_secret_key"] do
      key when is_binary(key) and key != "" -> {:ok, key}
      _ -> {:error, :no_key_for_mode}
    end
  end

  defp get_active_key(config, "live") do
    case config["live_secret_key"] do
      key when is_binary(key) and key != "" -> {:ok, key}
      _ -> {:error, :no_key_for_mode}
    end
  end

  defp get_active_key(_config, _mode), do: {:error, :no_key_for_mode}

  defp build_line_items(items) do
    Enum.map(items, fn item ->
      currency = (item["currency"] || "usd") |> String.downcase()
      price = item["price"] || 0
      unit_amount = to_unit_amount(price, currency)

      %{
        quantity: item["quantity"] || 1,
        price_data: %{
          currency: currency,
          unit_amount: unit_amount,
          product_data: %{
            name: item["name"] || "Item"
          }
        }
      }
    end)
  end

  defp to_unit_amount(price, currency) when currency in @zero_decimal_currencies do
    round(price)
  end

  defp to_unit_amount(price, _currency) do
    round(price * 100)
  end

  defp maybe_add_status(params, nil), do: params
  defp maybe_add_status(params, status), do: Map.put(params, :status, status)

  defp maybe_add_metadata(params, nil), do: params
  defp maybe_add_metadata(params, metadata) when map_size(metadata) == 0, do: params
  defp maybe_add_metadata(params, metadata), do: Map.put(params, :metadata, metadata)

  defp maybe_add_success_url(params, nil), do: params
  defp maybe_add_success_url(params, ""), do: params

  defp maybe_add_success_url(params, url) do
    Map.put(params, :after_completion, %{
      type: "redirect",
      redirect: %{url: url}
    })
  end
end
