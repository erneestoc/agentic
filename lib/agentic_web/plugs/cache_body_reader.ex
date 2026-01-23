defmodule AgenticWeb.Plugs.CacheBodyReader do
  @moduledoc """
  Custom body reader that caches the raw request body.

  This is necessary for webhook signature validation, which requires
  computing HMAC signatures over the exact raw body bytes before
  JSON parsing alters the data.

  ## Usage

  Configure in the endpoint's Plug.Parsers:

      plug Plug.Parsers,
        parsers: [:urlencoded, :multipart, :json],
        pass: ["*/*"],
        body_reader: {AgenticWeb.Plugs.CacheBodyReader, :read_body, []},
        json_decoder: Phoenix.json_library()

  Then access the raw body in your controller/plug:

      raw_body = conn.assigns[:raw_body]
  """

  @doc """
  Reads the request body and caches it in conn.assigns[:raw_body].

  Returns {:ok, body, conn} where conn has the raw body cached.
  """
  def read_body(conn, opts) do
    case Plug.Conn.read_body(conn, opts) do
      {:ok, body, conn} ->
        conn = Plug.Conn.assign(conn, :raw_body, body)
        {:ok, body, conn}

      {:more, partial, conn} ->
        # For large bodies, accumulate in chunks
        read_body_chunks(conn, opts, [partial])

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp read_body_chunks(conn, opts, acc) do
    case Plug.Conn.read_body(conn, opts) do
      {:ok, body, conn} ->
        full_body = IO.iodata_to_binary(Enum.reverse([body | acc]))
        conn = Plug.Conn.assign(conn, :raw_body, full_body)
        {:ok, full_body, conn}

      {:more, partial, conn} ->
        read_body_chunks(conn, opts, [partial | acc])

      {:error, reason} ->
        {:error, reason}
    end
  end
end
