require "forwardable"
require "yaml"

module Gempilot
  class RBSCollection
    ## The settings in an +rbs_collection.yaml+, read the way rbs reads them. It raises
    ## Invalid, naming the file, for a file rbs can't use or a rewrite would lose content from.
    ##
    ##   # rbs_collection.yaml
    ##   path: .gem_rbs_collection
    ##
    ##   document = Gempilot::RBSCollection::Document.new("rbs_collection.yaml")
    ##   document["path"] # => ".gem_rbs_collection"
    class Document
      extend Forwardable

      EMPTY = "the file is empty: delete it so rbs collection init writes a fresh one".freeze
      NOT_A_MAP = "the file must be a map of settings".freeze
      MANY_DOCUMENTS = "the file must hold one YAML document".freeze
      REPEATED_KEYS = "each setting must appear once".freeze
      private_constant :EMPTY, :NOT_A_MAP, :MANY_DOCUMENTS, :REPEATED_KEYS

      def_delegator :settings, :[]

      def initialize(path)
        @path = Pathname(path)
      end

      ## Writes the file with +updates+ in place of the settings they name.
      def write(updates)
        path.write(YAML.dump(settings.merge(updates)))
      end

      ## The file's name, without its directory.
      def name = path.basename.to_s

      ## Raises Invalid for +value+, naming the file and the +problem+.
      def refuse(problem, value)
        raise Invalid, "#{path}: #{problem}, got #{value.inspect}"
      end

      private

      attr_reader :path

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
