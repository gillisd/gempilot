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
    include Enumerable

    ## Raised, naming the file, for an +rbs_collection.yaml+ that rbs can't use as settings or
    ## that a rewrite would lose content from.
    class Invalid < StandardError; end

    def initialize(file)
      @settings_file = SettingsFile.new(file)
    end

    ## Yields each entry and returns the collection; without a block, returns an Enumerator.
    def each(&block)
      return enum_for(:each) unless block

      gems.each(&block)
      self
    end

    ## The file's name, without its directory.
    def to_s = settings_file.name

    ## The class and the file's name.
    def inspect = "#<#{self.class} #{self}>"

    def names = map(&:name)

    ## Adds a plain entry for +name+ after the others, and returns the collection.
    def add(name)
      gems << Entry.named(name)
      self
    end

    ## Removes every entry equal to +entry+, and returns the collection.
    def delete(entry)
      gems.delete(entry)
      self
    end

    ## Keeps the first entry equal to +entry+, removes the later ones, and returns the collection.
    def delete_repeats(entry)
      first = gems.index(entry)
      gems.reject!.with_index { |listed, index| index > first && listed == entry } if first
      self
    end

    ## Writes the list back when it differs from the file's, with the file's other settings and
    ## without its comments, as SettingsFile#write does, and returns the collection.
    def save
      list = map(&:settings)
      settings_file.write(gems: list) unless list == settings_file.gems
      self
    end

    private

    attr_reader :settings_file

    def gems
      @gems ||= settings_file.gems.map { Entry.new(it) }
    end
  end
end
