require "prism"

module Gempilot
  ## The paths a gem's own Ruby code in +lib/+ (+.rb+ and +.rake+) and +exe/+ loads with a
  ## literal +require+, each once and sorted. RBSStdlib#resolve names the stdlib among them.
  ##
  ##   # my_gem/lib/my_gem.rb
  ##   require "io/console"
  ##   require "json"
  ##
  ##   require "gempilot"
  ##   Gempilot::GemRequires.new("my_gem").paths
  ##   # => ["io/console", "json"]
  class GemRequires
    ## Raised for a source file Prism cannot parse.
    class ParseError < StandardError; end

    def initialize(root, exclude: [])
      @root = Pathname(root)
      @exclude = Array(exclude)
    end

    def paths
      sources.flat_map { requires_in(parse(it)) }.uniq.sort
    end

    ## Where it reads requires, the way +rake rbs:stdlib+ names it in a removal.
    ##
    ##   Gempilot::GemRequires.new("my_gem").to_s # => "lib/ or exe/"
    def to_s = @exclude.empty? ? "lib/ or exe/" : "lib/ or exe/ outside stdlib_exclude"

    private

    def sources
      files = @root.glob("lib/**/*.{rb,rake}").select(&:file?) + @root.glob("exe/*").select { ruby_script?(it) }
      files.reject { excluded?(it) }
    end

    def excluded?(file)
      path = file.relative_path_from(@root).to_s
      @exclude.any? { File.fnmatch?(it, path, File::FNM_PATHNAME | File::FNM_EXTGLOB) }
    end

    def ruby_script?(file)
      file.file? && file.open("rb") { it.gets.to_s.match?(/\A#!.*ruby/) }
    end

    def parse(file)
      result = Prism.parse_file(file.to_s)
      error = result.errors.first
      return result.value unless error

      raise ParseError, "#{file.relative_path_from(@root)}:#{error.location.start_line}: #{error.message}"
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
