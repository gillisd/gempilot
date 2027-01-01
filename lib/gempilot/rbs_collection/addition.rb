module Gempilot
  class RBSCollection
    ## A library to add to an RBSCollection. #apply adds it, and #to_s is the line
    ## +rake rbs:stdlib+ prints for it.
    ##
    ##   # rbs_collection.yaml lists erb
    ##   collection = Gempilot::RBSCollection.new("rbs_collection.yaml")
    ##   addition = Gempilot::RBSCollection::Addition.new(collection, "json")
    ##   addition.apply
    ##   collection.save
    ##   puts addition
    ##   # Added json to rbs_collection.yaml
    class Addition
      def initialize(collection, name)
        @collection = collection
        @name = name
      end

      def apply = collection.add(name)

      def to_s = "Added #{name} to #{collection}"

      private

      attr_reader :collection, :name
    end
  end
end
