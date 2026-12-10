module Gempilot
  class RBSCollection
    ## An entry an RBSCollection lists more than once. #apply keeps its first listing and removes
    ## the others, and #to_s is the line +rake rbs:stdlib+ prints for it.
    ##
    ##   # rbs_collection.yaml lists json, erb and json
    ##   collection = Gempilot::RBSCollection.new("rbs_collection.yaml")
    ##   deduplication = Gempilot::RBSCollection::Deduplication.new(collection, collection.first)
    ##   deduplication.apply
    ##   collection.save
    ##   puts deduplication
    ##   # Listed json once in rbs_collection.yaml: it was listed 2 times
    class Deduplication
      def initialize(collection, entry)
        @collection = collection
        @entry = entry
        @count = collection.count(entry)
      end

      def apply = collection.delete_repeats(entry)

      def to_s = "Listed #{entry.name} once in #{collection}: it was listed #{count} times"

      private

      attr_reader :collection, :entry, :count
    end
  end
end
