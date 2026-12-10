require "yaml"

module Gempilot
  class RBSCollection
    ## The shape of a YAML text, from its parse tree: how many documents it holds and which keys
    ## a map in its first document ends up with more than once, compared as its loader loads them.
    ##
    ##   outline = Gempilot::RBSCollection::Outline.new("gems: []\ngems: []\n", filename: "rbs_collection.yaml") do
    ##     YAML.safe_load(it)
    ##   end
    ##   outline.document_count # => 1
    ##   outline.repeated_keys  # => ["gems"]
    class Outline
      def initialize(text, filename:, &load)
        @stream = Psych.parse_stream(text, filename:)
        @load = load
      end

      def document_count = stream.children.size

      ## The keys some map ends up with more than once, counting the keys its merge keys bring in.
      def repeated_keys = maps.flat_map { repeats(keys_of(it)) }.uniq

      private

      attr_reader :stream, :load

      def maps
        root = stream.children.first&.root
        root ? root.grep(Psych::Nodes::Mapping) : []
      end

      # A map's loaded keys: its own, and those its merge keys bring in, which Psych merges over
      # the keys before them.
      def keys_of(map)
        map.children.each_slice(2).flat_map { |key, value| merge?(key, value) ? merged_keys(value) : [loaded(key)] }
      end

      def merged_keys(value)
        merged = value.is_a?(Psych::Nodes::Sequence) ? value.children : [value]
        merged.flat_map { keys_of(it) }
      end

      # As Psych reads one: a key that loads as "<<", not tagged as a string, whose value loads as
      # a map or a list of maps.
      def merge?(key, value)
        loaded(key) == "<<" && key.tag != "tag:yaml.org,2002:str" && mergeable?(value)
      end

      def mergeable?(value)
        case value
        when Psych::Nodes::Mapping then loaded(value).is_a?(Hash)
        when Psych::Nodes::Sequence then loaded(value).then { it.is_a?(Array) && it.all?(Hash) }
        else false
        end
      end

      def repeats(keys) = keys.tally.select { |_key, count| count > 1 }.keys

      def loaded(node) = load.call(yaml_of(node))

      # A node as a YAML document of its own, so it loads the way the whole text does.
      def yaml_of(node)
        document = Psych::Nodes::Document.new([], [], true)
        document.children << node
        Psych::Nodes::Stream.new.tap { it.children << document }.to_yaml
      end
    end
  end
end
