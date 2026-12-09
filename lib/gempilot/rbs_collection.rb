require "yaml"

module Gempilot
  ## A gem's +rbs_collection.yaml+. #sync_stdlib adds the given standard libraries that
  ## are missing and removes plain +name:+ entries for stdlib not given or retired by rbs;
  ## other entries stay. It returns what it added and removed.
  ##
  ##   # rbs_collection.yaml
  ##   gems:
  ##     - name: erb
  ##
  ##   collection = Gempilot::RBSCollection.new("rbs_collection.yaml")
  ##   collection.sync_stdlib(%w[json], stdlib: Gempilot::RBSStdlib.new)
  ##   # => [["json"], ["erb"]]
  class RBSCollection
    ## Raised when the file is not shaped the way rbs reads it.
    class Invalid < StandardError; end

    NOT_A_MAP = "the file must be a map of settings".freeze
    GEMS_NOT_A_LIST = '"gems" must be a list of entries like "- name: json"'.freeze
    ENTRY_NOT_A_MAP = 'each "gems" entry must be a map like "name: json"'.freeze
    EMPTY = "the file is empty: delete it so rbs collection init writes a fresh one".freeze
    MANY_DOCUMENTS = "the file must hold one YAML document".freeze
    DUPLICATE_KEYS = "each setting must appear once".freeze
    private_constant :NOT_A_MAP, :GEMS_NOT_A_LIST, :ENTRY_NOT_A_MAP, :EMPTY, :MANY_DOCUMENTS, :DUPLICATE_KEYS

    attr_reader :file

    def initialize(file)
      @file = Pathname(file)
    end

    # Adds the +required+ libraries that are missing and removes plain
    # (+name+-only) entries for libraries in +stdlib+ that are not +required+, or
    # that +stdlib+ says rbs retired.
    # Leaves the file untouched when nothing changes.
    def sync_stdlib(required, stdlib:)
      settings = load
      removed, kept = entries(settings).partition { stale?(it, required, stdlib) }
      added = required - kept.map { it["name"] }
      write(settings, kept + added.map { { "name" => it } }) unless added.empty? && removed.empty?
      [added, removed.map { it["name"] }]
    end

    private

    def write(settings, gems)
      file.write(YAML.dump(settings.merge("gems" => gems)))
    end

    def load
      text = file.read
      check_stream(Psych.parse_stream(text, filename: file.to_s))
      settings = YAML.safe_load(text, permitted_classes: [Symbol], filename: file.to_s)
      invalid(EMPTY, settings) unless settings
      invalid(NOT_A_MAP, settings) unless settings.is_a?(Hash)
      settings
    end

    # rbs reads only the first document and the last of repeated keys; rewriting would lose the rest.
    def check_stream(stream)
      documents = stream.children
      invalid(MANY_DOCUMENTS, documents.size) if documents.size > 1
      root = documents.first&.root
      check_keys(root) if root.is_a?(Psych::Nodes::Mapping)
    end

    def check_keys(mapping)
      keys = mapping.children.each_slice(2).map(&:first).grep(Psych::Nodes::Scalar).map(&:value)
      repeated = keys.select { keys.count(it) > 1 }.uniq
      invalid(DUPLICATE_KEYS, repeated) unless repeated.empty?
    end

    def entries(settings)
      list = settings["gems"] || []
      invalid(GEMS_NOT_A_LIST, list) unless list.is_a?(Array)
      list.each { invalid(ENTRY_NOT_A_MAP, it) unless it.is_a?(Hash) }
    end

    def stale?(entry, required, stdlib)
      name = entry["name"]
      entry.keys == ["name"] && (stdlib.retired?(name) || (stdlib.include?(name) && !required.include?(name)))
    end

    def invalid(problem, value)
      raise Invalid, "#{file}: #{problem}, got #{value.inspect}"
    end
  end
end
