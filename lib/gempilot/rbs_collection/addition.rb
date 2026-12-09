module Gempilot
  class RBSCollection
    ## A library to add to an RBSCollection. #apply adds it, and #to_s is the line
    ## +rake rbs:stdlib+ prints for it.
    ##
    ##   addition = Gempilot::RBSCollection::Addition.new(collection, "json")
    ##   addition.apply
    ##   puts addition
    ##   # Added json to rbs_collection.yaml
    Addition = Data.define(:collection, :name) do
      def apply = collection.add(name)

      def to_s = "Added #{name} to #{collection}"
    end
  end
end
