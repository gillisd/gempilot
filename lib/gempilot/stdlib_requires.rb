require "prism"

module Gempilot
  ## Lists the standard libraries that a gem's own Ruby code in +lib/+ (+.rb+ and +.rake+)
  ## and +exe/+ loads with a literal +require+, named the way +rbs_collection.yaml+ names them.
  ##
  ##   # my_gem/lib/my_gem.rb
  ##   require "io/console"
  ##   require "json"
  ##
  ##   require "gempilot"
  ##   Gempilot::StdlibRequires.new("my_gem", stdlib: Gempilot::RBSStdlib.new).names
  ##   # => ["io-console", "json"]
  class StdlibRequires
    ## Raised for a source file Prism cannot parse.
    class ParseError < StandardError; end

    def initialize(root, stdlib:, exclude: [])
      @root = Pathname(root)
      @stdlib = stdlib
      @exclude = exclude
    end

    def names
      required_paths.filter_map { library_name(it) }.uniq.sort
    end

    ## Where it reads requires, the way +rake rbs:stdlib+ names it in a removal.
    ##
    ##   Gempilot::StdlibRequires.new("my_gem", stdlib: Gempilot::RBSStdlib.new).to_s # => "lib/ or exe/"
    def to_s = @exclude.empty? ? "lib/ or exe/" : "lib/ or exe/ outside stdlib_exclude"

    private

    # RubyGems names the gem that holds the file. Libraries that are not gems go by rbs's
    # name: the hyphenated path (cgi/escape is cgi-escape) or the first segment (socket,
    # digest/sha2 is digest).
    def library_name(path)
      candidates = [Gem.find_default_spec(path)&.name, Gem::Specification.find_by_path(path)&.name,
                    *hyphenated_prefixes(path), path.split("/").first]
      candidates.find { @stdlib.include?(it) }
    end

    def hyphenated_prefixes(path)
      segments = path.split("/")
      segments.size.downto(2).map { segments.first(it).join("-") }
    end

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

    def required_paths
      sources.flat_map { requires_in(parse(it)) }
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
