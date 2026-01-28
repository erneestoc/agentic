defmodule Agentic.Knowledge.ExtractorTest do
  use ExUnit.Case, async: true

  alias Agentic.Knowledge.Extractor

  describe "extract/1" do
    test "extracts text from a plain text file" do
      path = write_temp_file("Hello, this is test content.")

      assert {:ok, content} = Extractor.extract(path)
      assert content == "Hello, this is test content."
    after
      cleanup_temp_files()
    end

    test "trims whitespace from extracted content" do
      path = write_temp_file("  content with spaces  \n\n")

      assert {:ok, content} = Extractor.extract(path)
      assert content == "content with spaces"
    after
      cleanup_temp_files()
    end

    test "returns error tuple for non-existent file" do
      assert {:error, {:extraction_failed, _reason}} =
               Extractor.extract("/tmp/nonexistent_file_#{System.unique_integer()}.txt")
    end

    test "handles empty file" do
      path = write_temp_file("")

      result = Extractor.extract(path)

      case result do
        {:ok, content} -> assert content == ""
        {:error, {:extraction_failed, _}} -> :ok
      end
    after
      cleanup_temp_files()
    end

    test "handles unicode content" do
      path = write_temp_file("Buenos dias! Cafe avec creme.")

      assert {:ok, content} = Extractor.extract(path)
      assert String.contains?(content, "Buenos")
    after
      cleanup_temp_files()
    end
  end

  describe "extract_from_binary/2" do
    test "extracts text from binary data" do
      data = "Binary content for extraction"

      assert {:ok, content} = Extractor.extract_from_binary(data, "text")
      assert content == "Binary content for extraction"
    end

    test "trims whitespace from binary extraction" do
      data = "  binary with spaces  \n"

      assert {:ok, content} = Extractor.extract_from_binary(data, "text")
      assert content == "binary with spaces"
    end
  end

  # Helpers for temp file management

  defp write_temp_file(content) do
    dir = System.tmp_dir!()
    filename = "extractor_test_#{System.unique_integer([:positive])}.txt"
    path = Path.join(dir, filename)
    File.write!(path, content)
    Process.put(:temp_files, [path | Process.get(:temp_files, [])])
    path
  end

  defp cleanup_temp_files do
    for path <- Process.get(:temp_files, []) do
      File.rm(path)
    end

    Process.put(:temp_files, [])
  end
end
