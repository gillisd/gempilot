require "yaml"

module Gempilot
  class RBSCollection
    ## The shape of a YAML text, from its parse tree: how many documents it holds and which keys
    ## a map in its first document gives more than once, compared as the caller loads them.
    ##
    ##   outline = Gempilot::RBSCollection::Outline.new("gems: []\ngems: []\n", filename: "rbs_collection.yaml")
    ##   outline.document_count                       # => 1
    ##   outline.repeated_keys { YAML.safe_load(it) } # => ["gems"]
    class Outline
      def initialize(text, filename:)
        @stream = Psych.parse_stream(text, filename:)
      end

      def document_count = stream.children.size

      ## The keys some map gives more than once. The block loads each key from YAML of its own.
      def repeated_keys
        keys_by_map.flat_map { |yamls| repeats(yamls.map { yield it }) }.uniq
      end

      private

      attr_reader :stream

      def maps
        root = stream.children.first&.root
        root ? root.grep(Psych::Nodes::Mapping) : []
      end

      # Each map's keys, each as YAML of its own.
      def keys_by_map = maps.map { |map| map.children.each_slice(2).map { yaml_of(it.first) } }

      def repeats(keys) = keys.tally.select { |_key, count| count > 1 }.keys

      # A key node as a YAML document of its own, so it loads the way the whole file does.
      def yaml_of(node)
        document = Psych::Nodes::Document.new([], [], true)
        document.children << node
        Psych::Nodes::Stream.new.tap { it.children << document }.to_yaml
      end
    end
  end
end
