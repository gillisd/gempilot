require "prism"

module Gempilot
  ## Lists the default gems (the libraries that ship with Ruby) that a gem's own
  ## code in +lib/+ and +exe/+ requires.
  ##
  ##   Gempilot::StdlibRequires.new("my_gem").names # => ["json", "optparse"]
  class StdlibRequires
    def initialize(root)
      @root = Pathname(root)
    end

    def names
      default_gems = Rubygems::Env.new.all_default_gems.map(&:name)
      required_paths.map { it.split("/").first }.uniq.select { default_gems.include?(it) }.sort
    end

    private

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
