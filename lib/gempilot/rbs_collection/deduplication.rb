module Gempilot
  class RBSCollection
    ## An entry an RBSCollection lists more than once. #apply keeps its first listing and removes
    ## the repeats, and #to_s is the line +rake rbs:stdlib+ prints for it.
    ##
    ##   # rbs_collection.yaml lists json, erb and json
    ##   collection = Gempilot::RBSCollection.new("rbs_collection.yaml")
    ##   deduplication = Gempilot::RBSCollection::Deduplication.new(collection, collection.first)
    ##   deduplication.apply
    ##   collection.save
    ##   puts deduplication
    ##   # Removed 1 repeated json entry from rbs_collection.yaml
    class Deduplication
      def initialize(collection, entry)
        @collection = collection
        @entry = entry
        @repeats = collection.count(entry) - 1
      end

      def apply = collection.delete_repeats(entry)

      def to_s = "Removed #{repeats} repeated #{entry.name} #{noun} from #{collection}"

      private

      attr_reader :collection, :entry, :repeats

      def noun = repeats == 1 ? "entry" : "entries"
    end
  end
end
