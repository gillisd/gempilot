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

      def keys_by_map = maps.map { keys_of(it) }

      # Each key as YAML of its own, leaving out merge keys: Psych merges their maps into the map
      # holding them, so they repeat no setting.
      def keys_of(map)
        pairs = map.children.each_slice(2).reject { |key, value| merge?(key, value) }
        pairs.map { |key, _value| yaml_of(key) }
      end

      # A "<<" key not tagged as a string, whose value is a map or a list of maps, as Psych reads one.
      def merge?(key, value)
        key.is_a?(Psych::Nodes::Scalar) && key.value == "<<" && key.tag != "tag:yaml.org,2002:str" &&
          mergeable?(value)
      end

      def mergeable?(value)
        value.is_a?(Psych::Nodes::Mapping) ||
          (value.is_a?(Psych::Nodes::Sequence) && value.children.all?(Psych::Nodes::Mapping))
      end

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
