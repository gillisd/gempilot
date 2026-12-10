require "forwardable"

module Gempilot
  ## The +gems:+ list of a gem's +rbs_collection.yaml+, as Entry objects. Changes stay in
  ## memory until #save writes the list back beside the file's other settings.
  ##
  ##   # rbs_collection.yaml
  ##   path: .gem_rbs_collection
  ##   gems:
  ##     - name: erb
  ##
  ##   collection = Gempilot::RBSCollection.new("rbs_collection.yaml")
  ##   collection.add("json")
  ##   collection.save
  ##   YAML.load_file("rbs_collection.yaml")
  ##   # => {"path" => ".gem_rbs_collection", "gems" => [{"name" => "erb"}, {"name" => "json"}]}
  class RBSCollection
    extend Forwardable
    include Enumerable

    ## Raised, naming the file, for an +rbs_collection.yaml+ that rbs can't use as settings or
    ## that a rewrite would lose content from.
    class Invalid < StandardError; end

    def_delegator :entries, :each
    def_delegator :settings_file, :name, :to_s

    def initialize(file)
      @settings_file = SettingsFile.new(file)
    end

    def names = map(&:name)

    def add(name)
      entries << Entry.named(name)
    end

    def delete(entry)
      entries.delete(entry)
    end

    def save
      settings_file.write("gems" => map(&:settings))
    end

    private

    attr_reader :settings_file

    def entries
      @entries ||= settings_file.gems.map { Entry.new(it) }
    end
  end
end
