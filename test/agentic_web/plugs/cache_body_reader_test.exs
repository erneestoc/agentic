defmodule AgenticWeb.Plugs.CacheBodyReaderTest do
  use ExUnit.Case, async: true
  use Plug.Test

  alias AgenticWeb.Plugs.CacheBodyReader

  describe "read_body/2" do
    test "caches body in conn assigns" do
      body = ~s({"key": "value"})
      conn = conn(:post, "/", body)

      assert {:ok, read_body, updated_conn} = CacheBodyReader.read_body(conn, [])
      assert read_body == body
      assert updated_conn.assigns[:raw_body] == body
    end

    test "handles empty body" do
      conn = conn(:post, "/", "")

      assert {:ok, "", updated_conn} = CacheBodyReader.read_body(conn, [])
      assert updated_conn.assigns[:raw_body] == ""
    end
  end
end
