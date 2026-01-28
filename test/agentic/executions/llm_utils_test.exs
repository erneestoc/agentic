defmodule Agentic.Executions.LLMUtilsTest do
  use ExUnit.Case, async: true

  alias Agentic.Executions.LLMUtils

  describe "clean_json_response/1" do
    test "strips ```json code fences" do
      assert LLMUtils.clean_json_response("```json\n{\"a\":1}\n```") == "{\"a\":1}"
    end

    test "strips ``` code fences without language" do
      assert LLMUtils.clean_json_response("```\n{\"b\":2}\n```") == "{\"b\":2}"
    end

    test "trims whitespace" do
      assert LLMUtils.clean_json_response("  {\"c\":3}  ") == "{\"c\":3}"
    end

    test "returns empty string for non-binary" do
      assert LLMUtils.clean_json_response(nil) == ""
      assert LLMUtils.clean_json_response(123) == ""
    end

    test "passes through clean JSON" do
      assert LLMUtils.clean_json_response("{\"key\":\"value\"}") == "{\"key\":\"value\"}"
    end
  end

  describe "clamp_confidence/1" do
    test "clamps values above 1.0" do
      assert LLMUtils.clamp_confidence(1.5) == 1.0
    end

    test "clamps values below 0.0" do
      assert LLMUtils.clamp_confidence(-0.5) == 0.0
    end

    test "passes through valid values" do
      assert LLMUtils.clamp_confidence(0.75) == 0.75
    end

    test "converts integers to floats" do
      assert LLMUtils.clamp_confidence(1) == 1.0
    end

    test "returns 0.0 for non-numeric" do
      assert LLMUtils.clamp_confidence(nil) == 0.0
      assert LLMUtils.clamp_confidence("high") == 0.0
    end
  end

  describe "parse_json_response/1" do
    test "parses clean JSON" do
      assert {:ok, %{"a" => 1}} = LLMUtils.parse_json_response("{\"a\":1}")
    end

    test "parses JSON wrapped in code fences" do
      assert {:ok, %{"a" => 1}} = LLMUtils.parse_json_response("```json\n{\"a\":1}\n```")
    end

    test "returns error for invalid JSON" do
      assert {:error, :invalid_json} = LLMUtils.parse_json_response("not json")
    end
  end

  describe "call_with_retry/2" do
    test "returns ok on first success" do
      assert {:ok, "result"} = LLMUtils.call_with_retry(fn -> {:ok, "result"} end)
    end

    test "returns error immediately for non-retryable errors" do
      assert {:error, :auth_failed} =
               LLMUtils.call_with_retry(fn -> {:error, :auth_failed} end,
                 max_retries: 1,
                 initial_delay: 1
               )
    end

    test "retries on rate limit error" do
      counter = :counters.new(1, [:atomics])

      result =
        LLMUtils.call_with_retry(
          fn ->
            :counters.add(counter, 1, 1)

            if :counters.get(counter, 1) <= 1 do
              {:error, :rate_limit}
            else
              {:ok, "recovered"}
            end
          end,
          max_retries: 2,
          initial_delay: 1
        )

      assert {:ok, "recovered"} = result
    end

    test "retries on server error" do
      counter = :counters.new(1, [:atomics])

      result =
        LLMUtils.call_with_retry(
          fn ->
            :counters.add(counter, 1, 1)

            if :counters.get(counter, 1) <= 1 do
              {:error, {:http_error, 500}}
            else
              {:ok, "recovered"}
            end
          end,
          max_retries: 2,
          initial_delay: 1
        )

      assert {:ok, "recovered"} = result
    end

    test "retries on invalid_json parse error" do
      counter = :counters.new(1, [:atomics])

      result =
        LLMUtils.call_with_retry(
          fn ->
            :counters.add(counter, 1, 1)

            if :counters.get(counter, 1) <= 1 do
              {:error, :invalid_json}
            else
              {:ok, "parsed"}
            end
          end,
          max_retries: 2,
          initial_delay: 1
        )

      assert {:ok, "parsed"} = result
    end
  end
end
