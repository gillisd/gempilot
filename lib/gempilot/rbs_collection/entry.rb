module Gempilot
  class RBSCollection
    ## One entry of the +gems:+ list, equal to any entry with the same settings. A plain entry
    ## gives only a name; any other key is a setting someone chose for that gem.
    ##
    ##   Gempilot::RBSCollection::Entry.named("json").plain?                               # => true
    ##   Gempilot::RBSCollection::Entry.new({ "name" => "json", "ignore" => true }).plain? # => false
    Entry = Data.define(:settings) do
      def self.named(name) = new({ "name" => name })

      def initialize(settings:)
        super(settings: Ractor.make_shareable(settings, copy: true))
      end

      def name = settings["name"]

      def plain? = settings.keys == ["name"] && name.is_a?(String)
    end
  end
end
