defmodule Agentic.Executions.NodeProcessors.CreatePaymentLink do
  @moduledoc """
  Processor for Create Payment Link nodes.

  Resolves template expressions in line items and metadata against workflow context,
  then calls the Stripe adapter to create a payment link.
  """

  @behaviour Agentic.Executions.NodeProcessors.Behaviour

  require Logger

  alias Agentic.Integrations.Stripe.Adapter

  @impl true
  def execute(node, context) do
    config = node.config

    credential_id = config["credential_id"] || config[:credential_id]
    currency = config["currency"] || config[:currency] || "usd"
    metadata = config["metadata"] || config[:metadata] || %{}
    success_url = config["success_url"] || config[:success_url] || ""
    raw_line_items = config["line_items"] || config[:line_items] || "[]"

    if is_nil(credential_id) do
      {:error, "Create Payment Link requires a credential_id"}
    else
      try do
        credential = Agentic.Credentials.get_credential!(credential_id)

        # Parse line_items if it's a JSON string
        line_items =
          case raw_line_items do
            items when is_binary(items) ->
              case Jason.decode(items) do
                {:ok, decoded} -> decoded
                {:error, _} -> []
              end

            items when is_list(items) ->
              items

            _ ->
              []
          end

        # Resolve template expressions in each line item
        resolved_items =
          Enum.map(line_items, fn item ->
            name = render_template(to_string(item["name"] || "Item"), context)
            price_str = render_template(to_string(item["price"] || "0"), context)

            price =
              case Float.parse(price_str) do
                {val, _} -> val
                :error -> 0.0
              end

            %{
              "name" => name,
              "price" => price,
              "quantity" => item["quantity"] || 1,
              "currency" => item["currency"] || currency
            }
          end)

        # Resolve template expressions in metadata values
        resolved_metadata =
          metadata
          |> Enum.map(fn {k, v} ->
            {to_string(k), render_template(to_string(v), context)}
          end)
          |> Enum.into(%{})

        # Determine stripe mode from context or default to test
        mode = Map.get(context, "__stripe_mode__", "test")

        # Resolve success_url template
        resolved_success_url = render_template(success_url, context)

        params = %{
          line_items: resolved_items,
          metadata: resolved_metadata,
          mode: mode,
          success_url: if(resolved_success_url != "", do: resolved_success_url, else: nil)
        }

        case Adapter.create_payment_link(credential, params) do
          {:ok, %{url: url, id: id}} ->
            {:ok, %{url: url, payment_link_id: id, mode: mode}}

          {:error, error_message} ->
            {:error, error_message}
        end
      rescue
        Ecto.NoResultsError ->
          {:error, "Stripe credential not found: #{credential_id}"}
      end
    end
  end

  defp render_template(template, context) when is_binary(template) do
    Regex.replace(~r/\{\{([^}]+)\}\}/, template, fn _, key ->
      key = String.trim(key)
      get_nested_value(context, String.split(key, ".")) |> to_string()
    end)
  end

  defp render_template(other, _context), do: other

  defp get_nested_value(data, []), do: data

  defp get_nested_value(data, [key | rest]) when is_map(data) do
    value =
      case Map.get(data, key) do
        nil -> Map.get(data, String.to_atom(key))
        val -> val
      end

    get_nested_value(value, rest)
  rescue
    ArgumentError -> nil
  end

  defp get_nested_value(_, _), do: nil
end
