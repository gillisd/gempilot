require "prism"

module Gempilot
  ## Lists the standard libraries that a gem's own code in +lib/+ and +exe/+
  ## requires, named the way +rbs_collection.yaml+ names them.
  ##
  ##   # lib/my_gem.rb
  ##   require "io/console"
  ##   require "json"
  ##
  ##   Gempilot::StdlibRequires.new("my_gem", stdlib: Gempilot::RBSStdlib.new.names).names
  ##   # => ["io-console", "json"]
  class StdlibRequires
    def initialize(root, stdlib:)
      @root = Pathname(root)
      @stdlib = stdlib
    end

    def names
      required_paths.map { library_name(it) }.uniq.select { @stdlib.include?(it) }.sort
    end

    private

    def library_name(path)
      Gem.find_default_spec(path)&.name || path.split("/").first
    end

    def sources
      @root.glob("lib/**/*.rb") + @root.glob("exe/*").select(&:file?)
    end

    def required_paths
      sources.flat_map { requires_in(Prism.parse_file(it.to_s).value) }
    end

    def requires_in(node)
      nested = node.compact_child_nodes.flat_map { requires_in(it) }
      path = literal_require(node)
      path ? [path, *nested] : nested
    end

    def literal_require(node)
      return unless node.is_a?(Prism::CallNode) && node.name == :require && node.receiver.nil?

      argument = node.arguments&.arguments&.first
      argument.unescaped if argument.is_a?(Prism::StringNode)
    end
  end
end
