module Gempilot
  ## A class or module constant resolved within a gem's namespace.
  ##
  ## Wraps raw user input (a bare suffix like +Services::Auth+ or a
  ## fully-qualified +MyGem::Services::Auth+) together with the gem's module
  ## and require path, and derives the qualified constant, file paths, and
  ## namespace pieces from a single parse.
  ##
  ## Every constant is rooted at the gem's module: bare input is prefixed with
  ## it, while input already starting with the gem's root segment is left as
  ## is. Rooting is matched on the first segment only, so an extension gem
  ## whose module is +My::Gem+ accepts any +My::...+ constant.
  GemConstant = Data.define(:input, :gem_module, :require_path, :file_names) do
    ## +file_names+ name the files of the constant's own segments, as the gem's Zeitwerk loader reads them.
    ## Paths exist only once they are given.
    ##
    ##   Gempilot::GemConstant.new(input: "HTMLParser", gem_module: "MyGem", require_path: "my_gem",
    ##                             file_names: ["html_parser"]).lib_path
    ##   # => "lib/my_gem/html_parser.rb"
    def initialize(input:, gem_module:, require_path:, file_names: nil)
      super
    end

    ## The fully-qualified constant, rooted at the gem module.
    def qualified
      input.start_with?("#{root_segment}::") ? input : "#{gem_module}::#{input}"
    end

    ## Namespace segments preceding the final constant name.
    def namespaces
      parts[0...-1]
    end

    ## The final class or module name.
    def name
      parts.last
    end

    ## Path to the constant's source file, e.g. +lib/my_gem/services/auth.rb+.
    def lib_path
      path_for("lib", ".rb")
    end

    ## Path to the constant's test file for +framework+ (+:rspec+ or
    ## +:minitest+). Mirrors +lib_path+ so the test always tracks the source,
    ## including for multi-segment (hyphenated) gem modules.
    def test_path(framework)
      framework == :rspec ? path_for("spec", "_spec.rb") : path_for("test", "_test.rb")
    end

    ## The segments below the part the constant shares with the gem module.
    ##
    ##   Gempilot::GemConstant.new(input: "MyGem::Auth", gem_module: "MyGem", require_path: "my_gem").own_parts
    ##   # => ["Auth"]
    def own_parts
      parts.drop(shared_parts.size)
    end

    ## The directory the constant's own segments start in, e.g. +lib/my_gem+.
    ##
    ##   Gempilot::GemConstant.new(input: "Auth", gem_module: "MyGem", require_path: "my_gem").base_directory
    ##   # => "lib/my_gem"
    def base_directory
      Pathname("lib").join(*gem_segments).to_s
    end

    private

    # The leading segments the constant shares with the gem module. Their directories are the gem's own, so
    # they come from the require path.
    def shared_parts
      parts.zip(gem_parts).take_while { |part, gem_part| part == gem_part }.map(&:first)
    end

    def gem_parts
      gem_module.split("::")
    end

    def gem_segments
      segments = Pathname(require_path).each_filename.to_a
      shared_parts == gem_parts ? segments : segments.first(shared_parts.size)
    end

    def root_segment
      gem_module.split("::").first
    end

    def parts
      qualified.split("::")
    end

    def path_segments
      raise ArgumentError, "#{qualified} has no file names from the gem's loader" unless file_names

      gem_segments + file_names
    end

    def path_for(root, suffix)
      "#{Pathname(root).join(*path_segments)}#{suffix}"
    end
  end
end
