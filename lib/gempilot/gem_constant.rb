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
  GemConstant = Data.define(:input, :gem_module, :require_path, :basename) do
    using String::Inflectable

    ## +basename+ names the constant's file when it isn't the underscored constant name, as for a command,
    ## whose file name CommandKit decides.
    ##
    ##   Gempilot::GemConstant.new(input: "CLI::Commands::AB", gem_module: "MyGem", require_path: "my_gem",
    ##                             basename: "a_b").lib_path
    ##   # => "lib/my_gem/cli/commands/a_b.rb"
    def initialize(input:, gem_module:, require_path:, basename: nil)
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
    ##   Gempilot::GemConstant.new(input: "Services::Auth", gem_module: "MyGem", require_path: "my_gem").own_parts
    ##   # => ["Services", "Auth"]
    def own_parts
      parts.drop(shared_parts.size)
    end

    ## Whether the constant is a constant path Ruby accepts and gempilot can name a file after.
    ##
    ##   Gempilot::GemConstant.new(input: "foo_bar", gem_module: "MyGem", require_path: "my_gem").valid?
    ##   # => false
    def valid?
      begin
        ConstantPath.valid?(qualified) && !path_segments.empty?
      rescue ArgumentError
        false
      end
    end

    ## The name of the constant's file, without its extension.
    ##
    ##   Gempilot::GemConstant.new(input: "HTMLParser", gem_module: "MyGem", require_path: "my_gem").file_name
    ##   # => "html_parser"
    def file_name
      basename || name.underscore
    end

    private

    def root_segment
      gem_parts.first
    end

    def parts
      qualified.split("::")
    end

    # The leading segments the constant shares with the gem module. Their directories are the gem's own, so they
    # come from the require path; underscoring them again could name a different directory (RSpec is not r_spec).
    def shared_parts
      parts.zip(gem_parts).take_while { |part, gem_part| part == gem_part }.map(&:first)
    end

    def path_segments
      return gem_segments if own_parts.empty?

      gem_segments + own_parts[...-1].map(&:underscore) + [file_name]
    end

    # The gem's own directories for the part of the gem module the constant shares.
    def gem_segments
      segments = Pathname(require_path).each_filename.to_a
      shared_parts == gem_parts ? segments : segments.first(shared_parts.size)
    end

    def path_for(root, suffix)
      "#{Pathname(root).join(*path_segments)}#{suffix}"
    end

    def gem_parts
      gem_module.split("::")
    end
  end
end
