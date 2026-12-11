require "yaml"

module Gempilot
  class RBSCollection
    ## The shape of a YAML text, from its parse tree: how many documents it holds, which keys a
    ## map in its first document ends up with more than once, which ordered-map tags it uses, the
    ## nodes of a top-level setting, and the settings' column. The block loads YAML the way the
    ## whole text is loaded.
    ##
    ##   outline = Gempilot::RBSCollection::Outline.new("gems: []\ngems: []\n", filename: "rbs_collection.yaml") do
    ##     YAML.safe_load(it)
    ##   end
    ##   outline.document_count                      # => 1
    ##   outline.repeated_keys                       # => ["gems"]
    ##   outline.ordered_map_tags                    # => []
    ##   outline.find_setting("gems").map(&:to_ruby) # => ["gems", []]
    ##   outline.settings_column                     # => 0
    class Outline
      STRING_TAG = "tag:yaml.org,2002:str".freeze
      ORDERED_MAP_TAGS = ["tag:yaml.org,2002:omap", "!omap"].freeze
      private_constant :STRING_TAG, :ORDERED_MAP_TAGS

      def initialize(text, filename:, &load)
        raise ArgumentError, "Outline needs a block that loads YAML" unless load

        @stream = Psych.parse_stream(text, filename:)
        @lines = TextLines.new(text)
        @load = load
      end

      def document_count = stream.children.size

      ## The keys some map ends up with more than once, counting the keys its merge keys bring in.
      def repeated_keys = nodes.grep(Psych::Nodes::Mapping).flat_map { repeats(keys_of(it)) }.uniq

      ## The ordered-map tags (+!!omap+) the first document uses.
      def ordered_map_tags = nodes.grep(Psych::Nodes::Sequence).map(&:tag).select { ORDERED_MAP_TAGS.include?(it) }.uniq

      ## The key and value nodes of the top-level setting whose key loads as +name+, or nil when
      ## the first document gives no such key of its own.
      def find_setting(name)
        return unless root.is_a?(Psych::Nodes::Mapping)

        root.children.each_slice(2).find { |key, _value| loaded(key) == name }
      end

      ## The column at which the first document's top-level settings start, or nil when it holds no
      ## map of settings.
      def settings_column
        return unless root.is_a?(Psych::Nodes::Mapping)

        # A map starts at its first key, or at the "?" before it. A tag or anchor on the map moves its
        # start onto them, on a line of their own; the first key's line then gives the column.
        first = root.children.first
        return root.start_column unless (root.tag || root.anchor) && first

        lines[first.start_line][/\A[ \t]*/].length
      end

      private

      attr_reader :stream, :lines, :load

      def root = stream.children.first&.root

      def nodes = root ? root.to_a : []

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
