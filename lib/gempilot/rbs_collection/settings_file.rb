module Gempilot
  class RBSCollection
    ## An +rbs_collection.yaml+, read the way rbs reads it and written in place, in UTF-8. Reading
    ## raises Invalid, naming the file, when rbs can't use the file as settings or a rewrite would
    ## lose content from it; YAML that does not parse raises Psych::SyntaxError, which names the
    ## file too.
    ##
    ##   # rbs_collection.yaml
    ##   gems: # stdlib the gem requires
    ##     - name: erb
    ##
    ##   settings_file = Gempilot::RBSCollection::SettingsFile.new("rbs_collection.yaml")
    ##   settings_file.gems # => [{"name" => "erb"}]
    ##   settings_file.write(gems: [{ "name" => "erb" }, { "name" => "json" }])
    ##   File.read("rbs_collection.yaml") # => "gems: # stdlib the gem requires\n  - name: erb\n  - name: json\n"
    class SettingsFile
      def initialize(path)
        @path = Pathname(path)
      end

      ## The file's name, without its directory.
      def name = path.basename.to_s

      ## The entries of the +gems:+ list, as a frozen copy; empty when the file gives no list.
      def gems = contents.gems

      ## Writes +gems+ as the file's +gems:+ list, keeping its comments and other settings as
      ## SettingsText#with_gems does, in UTF-8, and returns the file.
      def write(gems:)
        written = contents.with_gems(gems)
        path.binwrite(written.to_s)
        @contents = written
        self
      end

      private

      attr_reader :path

      def contents = @contents ||= SettingsText.new(utf8(path.binread), filename: path.to_s)

      # The file's +bytes+ as UTF-8 text: as they are when they are UTF-8, YAML's encoding; else read
      # in the locale's encoding, as rbs reads them, and converted as Psych converts them, taking
      # bytes that don't convert as UTF-8.
      def utf8(bytes)
        text = bytes.dup.force_encoding(Encoding::UTF_8)
        return text if text.valid_encoding?

        begin
          bytes.dup.force_encoding(Encoding.default_external).encode(Encoding::UTF_8)
        rescue EncodingError
          text
        end
      end
    end
  end
end
