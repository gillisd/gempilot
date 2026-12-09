module Gempilot
  class RBSCollection
    ## An entry to remove from an RBSCollection, and why. #apply removes it, and #to_s is
    ## the line +rake rbs:stdlib+ prints for it.
    ##
    ##   removal = Gempilot::RBSCollection::Removal.new(collection, collection.first, "nothing requires it")
    ##   removal.apply
    ##   puts removal
    ##   # Removed erb from rbs_collection.yaml: nothing requires it
    Removal = Data.define(:collection, :entry, :reason) do
      def apply = collection.delete(entry)

      def to_s = "Removed #{entry.name} from #{collection}: #{reason}"
    end
  end
end
