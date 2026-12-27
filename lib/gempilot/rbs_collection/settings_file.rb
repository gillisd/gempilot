module Gempilot
  class RBSCollection
    ## An +rbs_collection.yaml+, whose settings are read the way rbs reads them. Reading raises
    ## Invalid, naming the file, when rbs can't use the file as settings or a rewrite would lose
    ## content from it; YAML that does not parse raises Psych::SyntaxError, which names the file too.
    ##
    ##   # rbs_collection.yaml
    ##   gems: # stdlib the gem requires
    ##     - name: erb
    ##
    ##   settings_file = Gempilot::RBSCollection::SettingsFile.new("rbs_collection.yaml")
    ##   settings_file.gems # => [{"name" => "erb"}]
    ##   settings_file.write(gems: [{ "name" => "erb" }, { "name" => "json" }])
    ##   File.read("rbs_collection.yaml") # => "---\ngems:\n- name: erb\n- name: json\n"
    class SettingsFile
      def initialize(path)
        @path = Pathname(path)
      end

      ## The file's name, without its directory.
      def name = path.basename.to_s

      ## The entries of the +gems:+ list, as a frozen copy; empty when the file gives no list.
      def gems = contents.gems

      ## Writes the settings whole, with +gems+ as their +gems:+ list and without the file's
      ## comments, in the encoding the file was read in. Raises Invalid, leaving the file as it
      ## was, when that encoding lacks a character of the settings. Returns the file.
      def write(gems:)
        written = encode(contents.with_gems(gems).to_s)
        path.binwrite(written)
        @contents = SettingsText.new(written, filename: path.to_s)
        self
      end

      private

      attr_reader :path

      def contents = @contents ||= SettingsText.new(text, filename: path.to_s)

      # The file's bytes in the locale's encoding, as rbs reads them, or in UTF-8 when the locale
      # gives only ASCII or the bytes are not text in its encoding.
      def text
        @text ||= begin
          read = path.binread.force_encoding(Encoding.default_external)
          usable = read.valid_encoding? && read.encoding != Encoding::US_ASCII
          usable ? read : read.force_encoding(Encoding::UTF_8)
        end
      end

      def encode(written)
        begin
          written.encode(text.encoding)
        rescue EncodingError
          raise Invalid, "#{path}: the settings can't be written in #{text.encoding}: run rake under a UTF-8 locale"
        end
      end
    end
  end
end
