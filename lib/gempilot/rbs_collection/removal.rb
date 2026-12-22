module Gempilot
  class RBSCollection
    ## An entry to remove from an RBSCollection, and why. #apply removes it, and #to_s is
    ## the line +rake rbs:stdlib+ prints for it.
    ##
    ##   # rbs_collection.yaml lists erb
    ##   collection = Gempilot::RBSCollection.new("rbs_collection.yaml")
    ##   removal = Gempilot::RBSCollection::Removal.new(collection, collection.first, "nothing requires it")
    ##   removal.apply
    ##   collection.save
    ##   puts removal
    ##   # Removed erb from rbs_collection.yaml: nothing requires it
    class Removal
      def initialize(collection, entry, reason)
        @collection = collection
        @entry = entry
        @reason = reason
      end

      def apply = collection.delete(entry)

      def to_s = "Removed #{entry.name} from #{collection}: #{reason}"

      private

      attr_reader :collection, :entry, :reason
    end
  end
end
