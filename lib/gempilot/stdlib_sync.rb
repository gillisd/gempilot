module Gempilot
  ## How +rake rbs:stdlib+ brings an RBSCollection in line with the stdlib a gem requires:
  ## it lists each library the gem's code requires and drops plain entries for stdlib
  ## nothing requires or rbs retired.
  ##
  ##   # rbs_collection.yaml lists erb; lib/my_gem.rb requires json
  ##   stdlib = Gempilot::RBSStdlib.new
  ##   requires = Gempilot::StdlibRequires.new(".", stdlib:)
  ##   collection = Gempilot::RBSCollection.new("rbs_collection.yaml")
  ##   puts Gempilot::StdlibSync.new(collection, requires:, stdlib:).call
  ##   # Added json to rbs_collection.yaml
  ##   # Removed erb from rbs_collection.yaml: no Ruby file in lib/ or exe/ requires it
  class StdlibSync
    def initialize(collection, requires:, stdlib:)
      @collection = collection
      @requires = requires
      @stdlib = stdlib
    end

    ## Applies the changes, saves the collection, and returns the changes. The collection writes
    ## the file only when its list changed.
    def call
      changes = additions + removals
      changes.each(&:apply)
      collection.save
      changes
    end

    private

    attr_reader :collection, :requires, :stdlib

    def additions
      (required - collection.names).map { RBSCollection::Addition.new(collection, it) }
    end

    def removals
      collection.select(&:plain?).filter_map { removal(it) }
    end

    def removal(entry)
      reason = reason_to_remove(entry.name)
      RBSCollection::Removal.new(collection, entry, reason) if reason
    end

    def reason_to_remove(name)
      if stdlib.retired?(name)
        "rbs no longer ships it as stdlib"
      elsif stdlib.include?(name) && !required.include?(name)
        "no Ruby file in #{searched} requires it"
      end
    end

    def searched = requires.excluding? ? "lib/ or exe/ outside stdlib_exclude" : "lib/ or exe/"

    def required = @required ||= requires.names
  end
end
