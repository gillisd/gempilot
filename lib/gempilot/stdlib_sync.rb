module Gempilot
  ## How +rake rbs:stdlib+ brings an RBSCollection in line with the stdlib a gem requires:
  ## it lists each library the gem's code requires, once, and drops plain entries for stdlib
  ## rbs retired. With +prune+, it also drops plain entries for stdlib nothing requires.
  ##
  ##   # rbs_collection.yaml lists erb; lib/my_gem.rb requires json
  ##   requires = Gempilot::GemRequires.new(".")
  ##   collection = Gempilot::RBSCollection.new("rbs_collection.yaml")
  ##   stdlib = Gempilot::RBSStdlib.new
  ##   puts Gempilot::StdlibSync.new(collection, requires:, stdlib:).call
  ##   # Added json to rbs_collection.yaml
  ##   puts Gempilot::StdlibSync.new(collection, requires:, stdlib:, prune: true).call
  ##   # Removed erb from rbs_collection.yaml: no Ruby file in lib/ or exe/ requires it
  class StdlibSync
    def initialize(collection, requires:, stdlib:, prune: false)
      @collection = collection
      @requires = requires
      @stdlib = stdlib
      @prune = prune
      @required = []
    end

    ## Applies the changes, saves the collection, and returns the changes. Each call reads the
    ## gem's requires afresh, and the collection writes the file only when its list changed.
    def call
      @required = requires.paths.filter_map { stdlib.resolve(it) }.uniq.sort
      changes = additions + removals + deduplications
      changes.each(&:apply)
      collection.save
      changes
    end

    private

    attr_reader :collection, :requires, :stdlib, :required, :prune

    def additions
      (required - collection.names).map { RBSCollection::Addition.new(collection, it) }
    end

    def removals
      plain_entries.filter_map { removal(it) }
    end

    def deduplications
      repeated = plain_entries.select { required.include?(it.name) && collection.count(it) > 1 }
      repeated.map { RBSCollection::Deduplication.new(collection, it) }
    end

    def plain_entries = collection.select(&:plain?).uniq

    def removal(entry)
      reason = reason_to_remove(entry.name)
      RBSCollection::Removal.new(collection, entry, reason) if reason
    end

    def reason_to_remove(name)
      if stdlib.retired?(name)
        "rbs no longer ships it as stdlib"
      elsif prune && stdlib.include?(name) && !required.include?(name)
        "no Ruby file in #{requires} requires it"
      end
    end
  end
end
