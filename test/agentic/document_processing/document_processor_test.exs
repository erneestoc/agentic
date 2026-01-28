defmodule Agentic.DocumentProcessing.DocumentProcessorTest do
  use ExUnit.Case, async: true

  alias Agentic.DocumentProcessing.DocumentProcessor

  # JPEG magic bytes: 0xFF 0xD8
  @jpeg_header <<0xFF, 0xD8, 0xFF, 0xE0>> <> :binary.copy(<<0>>, 100)
  # PNG magic bytes: 0x89 0x50 0x4E 0x47
  @png_header <<0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A>> <> :binary.copy(<<0>>, 100)
  # GIF magic bytes: GIF8
  @gif_header <<0x47, 0x49, 0x46, 0x38, 0x39, 0x61>> <> :binary.copy(<<0>>, 100)
  # PDF magic bytes: %PDF
  @pdf_header <<0x25, 0x50, 0x44, 0x46, 0x2D, 0x31, 0x2E>> <> :binary.copy(<<0>>, 100)
  # WEBP magic bytes: RIFF....WEBP
  @webp_header <<0x52, 0x49, 0x46, 0x46, 0x00, 0x00, 0x00, 0x00, 0x57, 0x45, 0x42, 0x50>> <>
                 :binary.copy(<<0>>, 100)

  describe "process/2 - file validation" do
    test "rejects files larger than 10MB" do
      large_binary = :binary.copy(<<0>>, 11 * 1024 * 1024)

      assert {:error, {:file_too_large, _, _}} = DocumentProcessor.process(large_binary)
    end

    test "rejects unsupported format" do
      unknown_binary = :binary.copy(<<0xAA>>, 100)

      assert {:error, {:unsupported_format, _}} = DocumentProcessor.process(unknown_binary)
    end

    test "rejects unsupported format with continue mode returns ok with warning" do
      unknown_binary = :binary.copy(<<0xAA>>, 100)

      assert {:ok, result} = DocumentProcessor.process(unknown_binary, on_error: "continue")
      assert result.text == ""
      assert result.warning =~ "Unsupported format"
    end

    test "rejects file too large with continue mode returns ok with warning" do
      large_binary = :binary.copy(<<0>>, 11 * 1024 * 1024)

      assert {:ok, result} = DocumentProcessor.process(large_binary, on_error: "continue")
      assert result.text == ""
      assert result.warning =~ "File too large"
    end
  end

  describe "process/2 - document type detection" do
    test "detects JPEG format" do
      # Will fail at LLM call but proves format detection worked
      result = DocumentProcessor.process(@jpeg_header, provider: :unsupported_provider)
      assert {:error, {:unsupported_provider, :unsupported_provider}} = result
    end

    test "detects PNG format" do
      result = DocumentProcessor.process(@png_header, provider: :unsupported_provider)
      assert {:error, {:unsupported_provider, :unsupported_provider}} = result
    end

    test "detects GIF format" do
      result = DocumentProcessor.process(@gif_header, provider: :unsupported_provider)
      assert {:error, {:unsupported_provider, :unsupported_provider}} = result
    end

    test "detects PDF format" do
      result = DocumentProcessor.process(@pdf_header, provider: :unsupported_provider)
      assert {:error, {:unsupported_provider, :unsupported_provider}} = result
    end

    test "detects WEBP format" do
      result = DocumentProcessor.process(@webp_header, provider: :unsupported_provider)
      assert {:error, {:unsupported_provider, :unsupported_provider}} = result
    end
  end

  describe "process/2 - URL handling" do
    test "errors on invalid URL (download failure)" do
      assert {:error, {:download_failed, _}} =
               DocumentProcessor.process({:url, "http://localhost:1/nonexistent"})
    end

    test "errors on invalid URL with continue mode returns ok with warning" do
      assert {:ok, result} =
               DocumentProcessor.process({:url, "http://localhost:1/nonexistent"},
                 on_error: "continue"
               )

      assert result.text == ""
      assert result.warning =~ "Download failed"
    end
  end
end
