module Gempilot
  class RBSCollection
    ## The UTF-8 text a file's bytes hold, read as UTF-8 when they are UTF-8 made of characters YAML
    ## can hold, and otherwise in the locale's encoding, as rbs reads files. #encode gives a new text
    ## as bytes in that encoding, keeping the file's own bytes before and after what changed when
    ## those decode to the new text, else in that encoding throughout, else in UTF-8.
    ##
    ##   file_text = Gempilot::RBSCollection::FileText.new("# caf\xE9\ngems: []\n".b, locale: Encoding::ISO_8859_1)
    ##   file_text.text                                       # => "# café\ngems: []\n"
    ##   file_text.encode("# café\ngems:\n  - name: json\n") # => "# caf\xE9\ngems:\n  - name: json\n"
    class FileText
      # The characters YAML can hold; bytes in another encoding read as UTF-8 often hold others.
      PRINTABLE = /\A[\t\n\r\x20-\x7E\u0085\u00A0-\uD7FF\uE000-\uFFFD\u{10000}-\u{10FFFF}]*\z/
      private_constant :PRINTABLE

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

      ## +new_text+ as bytes for the file, which decode to +new_text+.
      def encode(new_text)
        [keep_bytes(new_text), whole(new_text)].compact.find { decodes_to?(it, new_text) } || new_text.b
      end

      private

      attr_reader :bytes, :locale

      def source = @source ||= bytes.dup.force_encoding(utf8? ? Encoding::UTF_8 : locale)

      def utf8?
        candidate = bytes.dup.force_encoding(Encoding::UTF_8)
        candidate.valid_encoding? && candidate.match?(PRINTABLE)
      end

      def decodes_to?(written, new_text)
        begin
          written.dup.force_encoding(encoding).encode(Encoding::UTF_8) == new_text
        rescue EncodingError
          false
        end
      end

      # +new_text+ in the source's encoding, with the source's own bytes before and after what changed;
      # nil when the encoding lacks one of its characters.
      def keep_bytes(new_text)
        begin
          head, tail = unchanged_ends(new_text)
          (source[0, head] + changed(new_text, head, tail) + source_end(tail)).b
        rescue EncodingError
          nil
        end
      end

      # +new_text+ in the source's encoding throughout; nil when the encoding lacks one of its characters.
      def whole(new_text)
        begin
          new_text.encode(encoding).b
        rescue EncodingError
          nil
        end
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
