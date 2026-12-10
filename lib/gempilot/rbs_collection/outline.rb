require "yaml"

module Gempilot
  class RBSCollection
    ## The shape of a YAML text, from its parse tree: how many documents it holds, which keys a
    ## map in its first document ends up with more than once, and which ordered-map tags it uses.
    ## The block loads YAML the way the whole text is loaded.
    ##
    ##   outline = Gempilot::RBSCollection::Outline.new("gems: []\ngems: []\n", filename: "rbs_collection.yaml") do
    ##     YAML.safe_load(it)
    ##   end
    ##   outline.document_count   # => 1
    ##   outline.repeated_keys    # => ["gems"]
    ##   outline.ordered_map_tags # => []
    class Outline
      STRING_TAG = "tag:yaml.org,2002:str".freeze
      ORDERED_MAP_TAGS = ["tag:yaml.org,2002:omap", "!omap"].freeze
      private_constant :STRING_TAG, :ORDERED_MAP_TAGS

      def initialize(text, filename:, &load)
        raise ArgumentError, "Outline needs a block that loads YAML" unless load

        @stream = Psych.parse_stream(text, filename:)
        @load = load
      end

      def document_count = stream.children.size

      ## The keys some map ends up with more than once, counting the keys its merge keys bring in.
      def repeated_keys = nodes.grep(Psych::Nodes::Mapping).flat_map { repeats(keys_of(it)) }.uniq

      ## The ordered-map tags (+!!omap+) the first document uses.
      def ordered_map_tags = nodes.grep(Psych::Nodes::Sequence).map(&:tag).select { ORDERED_MAP_TAGS.include?(it) }.uniq

      private

      attr_reader :stream, :load

      def nodes
        root = stream.children.first&.root
        root ? root.to_a : []
      end

      def keys_of(map) = map.children.each_slice(2).flat_map { |key, value| keys_given(key, value) }

      # The keys a pair gives its map: its own key, or for a merge key the keys of the maps it
      # merges in, which Psych merges over the keys before it.
      def keys_given(key, value)
        name = loaded(key)
        merged = merged_maps(name, key, value)
        merged ? merged.flat_map(&:keys) : [name]
      end

      # The maps a merge key merges in, as Psych's loader decides: a key that loads as "<<", not
      # tagged as a string, whose value loads as a map or as a list of maps. Otherwise nil.
      def merged_maps(name, key, value)
        return unless name == "<<" && key.tag != STRING_TAG

        maps = case value
               when Psych::Nodes::Mapping then [loaded(value)]
               when Psych::Nodes::Sequence then loaded(value).reverse_each.to_a
               end
        maps if maps&.all?(Hash)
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
