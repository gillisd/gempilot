module Gempilot
  class RBSCollection
    ## The text a file's bytes hold, read as rbs reads them when Ruby has no default_internal:
    ## converted from the locale's encoding, or taken as UTF-8 when they don't convert. #encode gives
    ## a new text as bytes rbs reads as it, keeping the file's own bytes before and after what changed
    ## when it can, or nil when none would.
    ##
    ##   file_text = Gempilot::RBSCollection::FileText.new("# caf\xE9\ngems: []\n".b, locale: Encoding::ISO_8859_1)
    ##   file_text.text                                       # => "# café\ngems: []\n"
    ##   file_text.encode("# café\ngems:\n  - name: json\n") # => "# caf\xE9\ngems:\n  - name: json\n"
    class FileText
      def initialize(bytes, locale:)
        @bytes = bytes.b
        @locale = locale
      end

      ## The text, in UTF-8.
      def text = decoded.first

      ## +new_text+ as bytes rbs reads as +new_text+: the file's own bytes before and after what
      ## changed, or else the whole text in the file's encoding, the locale's or UTF-8; nil when rbs
      ## would read none of them as +new_text+.
      def encode(new_text) = candidates(new_text).find { decode(it).first == new_text }

      private

      attr_reader :bytes, :locale

      def decoded = @decoded ||= decode(bytes)

      def encoding = decoded.last

      # +raw+ as rbs reads it, and the encoding it reads it in: converted from the locale's encoding, as
      # Psych converts it, or taken as UTF-8 when it doesn't convert.
      def decode(raw)
        begin
          [raw.dup.force_encoding(locale).encode(Encoding::UTF_8), locale]
        rescue EncodingError
          [raw.dup.force_encoding(Encoding::UTF_8), Encoding::UTF_8]
        end
      end

      def candidates(new_text)
        [keep_bytes(new_text), *[encoding, locale, Encoding::UTF_8].uniq.map { whole(new_text, it) }].compact
      end

      def source = @source ||= bytes.dup.force_encoding(encoding)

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

      # +new_text+ in +target+; nil when +target+ lacks one of its characters.
      def whole(new_text, target)
        begin
          new_text.encode(target).b
        rescue EncodingError
          nil
        end
      end

      # The part of +new_text+ between its unchanged +head+ and +tail+, in the source's encoding.
      def changed(new_text, head, tail) = new_text[head...(new_text.length - tail)].encode(encoding)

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
