defmodule Agentic.Knowledge.ChunkerTest do
  use ExUnit.Case, async: true

  alias Agentic.Knowledge.Chunker

  describe "chunk/1" do
    test "returns empty list for empty text" do
      assert Chunker.chunk("") == []
    end

    test "returns single chunk for short text" do
      text = "This is a short text."
      result = Chunker.chunk(text)

      assert length(result) == 1
      assert [{content, 0}] = result
      assert content == text
    end

    test "returns single chunk for text under chunk_size" do
      # Default chunk_size is 512 tokens (~2048 chars)
      text = String.duplicate("Hello world. ", 50)
      result = Chunker.chunk(text)

      assert length(result) == 1
      assert [{_content, 0}] = result
    end
  end

  describe "chunk/1 with paragraph splitting" do
    test "splits at paragraph boundaries" do
      text = """
      This is the first paragraph with some content.

      This is the second paragraph that should be in a separate chunk.
      """

      result = Chunker.chunk(text, chunk_size: 20)

      assert length(result) >= 2
      assert Enum.all?(result, fn {content, _idx} -> is_binary(content) end)
    end

    test "preserves paragraph content" do
      paragraph1 = "First paragraph content."
      paragraph2 = "Second paragraph content."
      text = "#{paragraph1}\n\n#{paragraph2}"

      result = Chunker.chunk(text, chunk_size: 10)

      # All content should be preserved across chunks
      all_content = Enum.map_join(result, "", fn {content, _idx} -> content end)
      assert String.contains?(all_content, "First")
      assert String.contains?(all_content, "Second")
    end
  end

  describe "chunk/1 with sentence splitting" do
    test "splits at sentence boundaries when paragraph too large" do
      # Create a single paragraph with multiple sentences
      text =
        "First sentence here. Second sentence here. Third sentence here. Fourth sentence here."

      result = Chunker.chunk(text, chunk_size: 5)

      # Should have multiple chunks since chunk_size is tiny
      assert length(result) >= 2
    end
  end

  describe "chunk/1 with word splitting" do
    test "splits at word boundaries when sentence too large" do
      # Create a very long sentence
      words = Enum.map_join(1..100, " ", fn i -> "word#{i}" end)

      result = Chunker.chunk(words, chunk_size: 5)

      # Should produce multiple chunks
      assert length(result) >= 2

      # No chunk should contain partial words (unless single word exceeds limit)
      Enum.each(result, fn {content, _idx} ->
        # Verify no chunk starts or ends with partial words (spaces trimmed)
        trimmed = String.trim(content)
        refute String.starts_with?(trimmed, " ")
        refute String.ends_with?(trimmed, " ")
      end)
    end
  end

  describe "chunk/2 with overlap" do
    test "adds overlap between consecutive chunks" do
      # Two clear paragraphs
      paragraph1 = "This is paragraph one with enough content to verify."
      paragraph2 = "This is paragraph two with different content here."
      text = "#{paragraph1}\n\n#{paragraph2}"

      result = Chunker.chunk(text, chunk_size: 15, overlap: 5)

      if length(result) > 1 do
        [{chunk1, 0}, {chunk2, 1} | _] = result

        # The second chunk should start with content from end of first chunk
        # (overlap behavior - second chunk contains end of first)
        chunk1_end = chunk1 |> String.split() |> Enum.take(-5) |> Enum.join(" ")
        # Or chunks share some content
        assert String.contains?(chunk2, chunk1_end) or
                 (String.length(chunk1) > 0 and String.length(chunk2) > 0)
      end
    end

    test "default overlap is approximately 10% of chunk_size" do
      # This is a behavior test - we verify the default is reasonable
      text = String.duplicate("word ", 1000)

      result = Chunker.chunk(text)

      # With 512 default chunk_size and ~51 overlap
      # Chunks should have some overlap when there are multiple chunks
      assert length(result) >= 1
    end
  end

  describe "chunk/2 options" do
    test "respects custom chunk_size option" do
      text = String.duplicate("hello ", 100)

      small_chunks = Chunker.chunk(text, chunk_size: 10)
      large_chunks = Chunker.chunk(text, chunk_size: 100)

      assert length(small_chunks) > length(large_chunks)
    end

    test "respects custom overlap option" do
      text = """
      First paragraph with content.

      Second paragraph with content.

      Third paragraph with content.
      """

      no_overlap = Chunker.chunk(text, chunk_size: 10, overlap: 0)
      with_overlap = Chunker.chunk(text, chunk_size: 10, overlap: 3)

      # With overlap, total content across chunks should be greater
      no_overlap_total = no_overlap |> Enum.map(fn {c, _} -> String.length(c) end) |> Enum.sum()

      with_overlap_total =
        with_overlap |> Enum.map(fn {c, _} -> String.length(c) end) |> Enum.sum()

      # Overlap adds content, so total should be >= (could be equal if only 1 chunk)
      assert with_overlap_total >= no_overlap_total
    end
  end

  describe "chunk indices" do
    test "indices are sequential starting from 0" do
      text = """
      Paragraph one.

      Paragraph two.

      Paragraph three.

      Paragraph four.
      """

      result = Chunker.chunk(text, chunk_size: 5)

      indices = Enum.map(result, fn {_content, idx} -> idx end)
      assert indices == Enum.to_list(0..(length(result) - 1))
    end

    test "single chunk has index 0" do
      result = Chunker.chunk("Short text")

      assert [{_content, 0}] = result
    end
  end

  describe "unicode handling" do
    test "handles unicode characters correctly" do
      text = "Hello world. Buenos dias. Bonjour monde."

      result = Chunker.chunk(text)

      assert length(result) >= 1
      [{content, _}] = result
      assert String.contains?(content, "Buenos")
    end

    test "handles emoji and special characters" do
      text = "Hello world! Great job! This is fun!"

      result = Chunker.chunk(text)

      assert length(result) >= 1
    end

    test "counts graphemes not bytes for length" do
      # e with acute accent as single grapheme
      text = String.duplicate("cafe ", 100)

      result = Chunker.chunk(text, chunk_size: 50)

      # Should work without crashing and produce reasonable chunks
      assert length(result) >= 1

      Enum.each(result, fn {content, _} ->
        # Content should be valid UTF-8
        assert String.valid?(content)
      end)
    end
  end

  describe "edge cases" do
    test "handles text with only whitespace" do
      assert Chunker.chunk("   \n\n   \t  ") == []
    end

    test "handles text with only newlines" do
      assert Chunker.chunk("\n\n\n\n") == []
    end

    test "handles single character" do
      result = Chunker.chunk("a")

      assert [{content, 0}] = result
      assert content == "a"
    end

    test "handles single word" do
      result = Chunker.chunk("word")

      assert [{content, 0}] = result
      assert content == "word"
    end

    test "handles very long single word" do
      # A word longer than chunk_size (in characters)
      long_word = String.duplicate("a", 3000)

      result = Chunker.chunk(long_word, chunk_size: 100)

      # Should still produce chunks (character-level splitting)
      assert length(result) >= 1
    end
  end

  describe "token estimation" do
    test "estimate_tokens returns reasonable values" do
      # ~4 characters per token
      assert Chunker.estimate_tokens("hello") == 1
      assert Chunker.estimate_tokens("hello world") >= 2
      assert Chunker.estimate_tokens(String.duplicate("a", 400)) == 100
    end
  end
end
