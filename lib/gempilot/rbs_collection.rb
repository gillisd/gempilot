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

    ## Raised when the file is not shaped the way rbs reads it.
    class Invalid < StandardError; end

    NOT_A_LIST = '"gems" must be a list of entries like "- name: json"'.freeze
    ENTRY_NOT_A_MAP = 'each "gems" entry must be a map like "name: json"'.freeze
    private_constant :NOT_A_LIST, :ENTRY_NOT_A_MAP

    def_delegator :entries, :each
    def_delegator :document, :name, :to_s

    def initialize(file)
      @document = Document.new(file)
    end

    def names = map(&:name)

    def add(name)
      entries << Entry.named(name)
    end

    def delete(entry)
      entries.delete(entry)
    end

    def save
      document.write("gems" => map(&:settings))
    end

    private

    attr_reader :document

    def entries
      @entries ||= listed.map { Entry.new(it) }
    end

    def listed
      list = document["gems"] || []
      document.refuse(NOT_A_LIST, list) unless list.is_a?(Array)
      list.each { document.refuse(ENTRY_NOT_A_MAP, it) unless it.is_a?(Hash) }
    end
  end
end
