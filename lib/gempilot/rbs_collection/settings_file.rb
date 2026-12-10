require "yaml"

module Gempilot
  class RBSCollection
    ## The settings of an +rbs_collection.yaml+, read the way rbs reads them. It raises Invalid,
    ## naming the file, when rbs can't use the file as settings or a rewrite would lose content
    ## from it; YAML that does not parse raises Psych::SyntaxError, which names the file too.
    ##
    ##   # rbs_collection.yaml
    ##   gems:
    ##     - name: erb
    ##
    ##   settings_file = Gempilot::RBSCollection::SettingsFile.new("rbs_collection.yaml")
    ##   settings_file.gems # => [{"name" => "erb"}]
    class SettingsFile
      EMPTY = "the file is empty: delete it so rbs collection init writes a fresh one".freeze
      NOT_A_MAP = "the file must be a map of settings".freeze
      MANY_DOCUMENTS = "the file must hold one YAML document".freeze
      REPEATED_KEYS = "each setting must appear once".freeze
      NOT_A_LIST = '"gems" must be a list of entries like "- name: json"'.freeze
      ENTRY_NOT_A_MAP = 'each "gems" entry must be a map like "name: json"'.freeze
      private_constant :EMPTY, :NOT_A_MAP, :MANY_DOCUMENTS, :REPEATED_KEYS, :NOT_A_LIST, :ENTRY_NOT_A_MAP

      def initialize(path)
        @path = Pathname(path)
      end

      ## The file's name, without its directory.
      def name = path.basename.to_s

      ## The entries of the +gems:+ list, as a frozen copy; empty when the file gives no list.
      def gems
        list = settings["gems"] || []
        refuse(NOT_A_LIST, list) unless list.is_a?(Array)
        list.each { refuse(ENTRY_NOT_A_MAP, it) unless it.is_a?(Hash) }
        Ractor.make_shareable(list, copy: true)
      end

      ## Writes the file with +updates+ in place of the settings they name, and returns the
      ## file. The rewrite drops the file's comments and reformats it.
      def write(updates)
        merged = settings.merge(updates)
        path.write(YAML.dump(merged))
        @settings = Ractor.make_shareable(merged, copy: true)
        self
      end

      private

      attr_reader :path

      def refuse(problem, value)
        raise Invalid, "#{path}: #{problem}, got #{value.inspect}"
      end

      def settings
        @settings ||= begin
          refuse_lossy_rewrite
          loaded_map
        end
      end

      # rbs reads only the first document and the last of a repeated key; a rewrite would lose the rest.
      def refuse_lossy_rewrite
        refuse(MANY_DOCUMENTS, outline.document_count) if outline.document_count > 1
        refuse(REPEATED_KEYS, outline.repeated_keys) if outline.repeated_keys.any?
      end

      def loaded_map
        loaded = YAML.safe_load(text, permitted_classes: [Symbol], filename: path.to_s)
        refuse(EMPTY, loaded) unless loaded
        refuse(NOT_A_MAP, loaded) unless loaded.is_a?(Hash)
        loaded
      end

      def outline = @outline ||= Outline.new(text, filename: path.to_s)

      def text = @text ||= path.read
    end
  end
end
