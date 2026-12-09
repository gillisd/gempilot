require "yaml"

module Gempilot
  class RBSCollection
    ## The shape of a YAML text before it is loaded: how many documents it holds and which
    ## top-level keys it gives more than once.
    ##
    ##   outline = Gempilot::RBSCollection::Outline.new("gems: []\ngems: []\n", filename: "rbs_collection.yaml")
    ##   outline.document_count # => 1
    ##   outline.repeated_keys  # => ["gems"]
    class Outline
      def initialize(text, filename:)
        @stream = Psych.parse_stream(text, filename:)
      end

      def document_count = stream.children.size

      def repeated_keys = top_level_keys.tally.select { |_key, count| count > 1 }.keys

      private

      attr_reader :stream

      # A key that is not a plain scalar, such as a list, can't repeat a setting's name.
      def top_level_keys
        root = stream.children.first&.root
        return [] unless root.is_a?(Psych::Nodes::Mapping)

        root.children.each_slice(2).map(&:first).grep(Psych::Nodes::Scalar).map(&:value)
      end
    end
  end
end
