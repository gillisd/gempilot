module Gempilot
  class RBSCollection
    ## An +rbs_collection.yaml+, whose settings are read the way rbs reads them, written in place in
    ## the file's own encoding (see FileText). Reading raises Invalid, naming the file, when rbs can't
    ## use the file as settings or a rewrite would lose content from it; YAML that does not parse
    ## raises Psych::SyntaxError, which names the file too.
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

      ## Writes +gems+ as the file's +gems:+ list, as SettingsText#with_gems edits it, in bytes rbs reads
      ## as that text (see FileText); or else whole, as SettingsText#rewritten_with_gems gives it, in
      ## such bytes or in UTF-8. Returns the file.
      def write(gems:)
        written = contents.with_gems(gems)
        bytes = file_text.encode(written.to_s)
        unless bytes
          written = contents.rewritten_with_gems(gems)
          bytes = file_text.encode(written.to_s) || written.to_s.b
        end
        path.binwrite(bytes)
        @contents = written
        self
      end

      private

      attr_reader :path

      def contents = @contents ||= SettingsText.new(file_text.text, filename: path.to_s)

      def file_text = @file_text ||= FileText.new(path.binread, locale: Encoding.default_external)
    end
  end
end
