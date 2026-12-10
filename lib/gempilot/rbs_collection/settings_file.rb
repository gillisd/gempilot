module Gempilot
  class RBSCollection
    ## An +rbs_collection.yaml+, read the way rbs reads it and written in place. Reading raises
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
      ## SettingsText#with_gems does, in the encoding the file was read in, and returns the file.
      def write(gems:)
        written = contents.with_gems(gems)
        path.write(written.to_s.encode(encoding))
        @contents = written
        self
      end

      private

      attr_reader :path

      def contents = @contents ||= SettingsText.new(utf8(path.read), filename: path.to_s)

      # +raw+, read in the locale's encoding as rbs reads it, in UTF-8 the way Psych takes it:
      # converted when it converts, else its bytes taken as UTF-8.
      def utf8(raw)
        return raw.dup.force_encoding(Encoding::UTF_8) if raw.ascii_only?

        begin
          raw.encode(Encoding::UTF_8).tap { @encoding = raw.encoding }
        rescue EncodingError
          raw.dup.force_encoding(Encoding::UTF_8)
        end
      end

      # The encoding the file's text was converted from, or else UTF-8.
      def encoding = @encoding || Encoding::UTF_8
    end
  end
end
