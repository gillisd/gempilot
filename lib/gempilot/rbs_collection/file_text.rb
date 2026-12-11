module Gempilot
  class RBSCollection
    ## The UTF-8 text a file's bytes hold, and the bytes a new text needs. The bytes are read as
    ## UTF-8 when they are UTF-8 that YAML can hold, and otherwise in the locale's encoding, as rbs
    ## reads files. A new text goes back in the encoding the bytes were read in, keeping the old
    ## bytes wherever the text is unchanged, or in UTF-8 when it has a character that encoding lacks.
    ##
    ##   file_text = Gempilot::RBSCollection::FileText.new("# caf\xE9\ngems: []\n".b, locale: Encoding::ISO_8859_1)
    ##   file_text.text                                       # => "# café\ngems: []\n"
    ##   file_text.encode("# café\ngems:\n  - name: json\n") # => "# caf\xE9\ngems:\n  - name: json\n"
    class FileText
      def initialize(bytes, locale:)
        @bytes = bytes.b
        @locale = locale
      end

      ## The text, in UTF-8. Bytes that don't convert from the locale's encoding are taken as UTF-8,
      ## as Psych takes them.
      def text
        @text ||= begin
          source.encode(Encoding::UTF_8)
        rescue EncodingError
          bytes.dup.force_encoding(Encoding::UTF_8)
        end
      end

      ## +new_text+ as bytes for the file.
      def encode(new_text)
        begin
          keep_bytes(new_text)
        rescue EncodingError
          new_text.b
        end
      end

      private

      attr_reader :bytes, :locale

      def source = @source ||= bytes.dup.force_encoding(utf8? ? Encoding::UTF_8 : locale)

      # UTF-8 bytes read in another encoding often decode to C1 control characters, which YAML refuses.
      def utf8?
        candidate = bytes.dup.force_encoding(Encoding::UTF_8)
        candidate.valid_encoding? && candidate.each_char.none? { c1_control?(it) }
      end

      def c1_control?(char) = (0x80..0x9F).cover?(char.ord) && char.ord != 0x85

      # +new_text+ in the source's encoding, with the source's own bytes before and after what changed.
      def keep_bytes(new_text)
        head, tail = unchanged_ends(new_text)
        (source[0, head] + changed(new_text, head, tail) + source_end(tail)).b
      end

      # The part of +new_text+ between its unchanged +head+ and +tail+, in the source's encoding.
      def changed(new_text, head, tail) = new_text[head...(new_text.length - tail)].encode(encoding)

      def encoding = source.encoding

      def source_end(length) = source[(source.length - length)..]

      # How many characters +new_text+ shares with the text at its start, and then at its end.
      def unchanged_ends(new_text)
        old_chars = text.chars
        new_chars = new_text.chars
        head = shared_length(old_chars, new_chars)
        [head, shared_length(old_chars.drop(head).reverse, new_chars.drop(head).reverse)]
      end

      def shared_length(old_chars, new_chars) = old_chars.zip(new_chars).take_while { |old, new| old == new }.size
    end
  end
end
