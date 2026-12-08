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
  GemConstant = Data.define(:input, :gem_module, :require_path) do
    using String::Inflectable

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

    ## Whether the constant is one Ruby accepts as a constant path.
    ##
    ##   Gempilot::GemConstant.new(input: "foo_bar", gem_module: "MyGem", require_path: "my_gem").valid?
    ##   # => false
    def valid?
      ConstantPath.valid?(qualified)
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
      gem_segments = Pathname(require_path).each_filename.to_a
      gem_segments = gem_segments.first(shared_parts.size) unless shared_parts == gem_parts
      gem_segments + own_parts.map(&:underscore)
    end

    def path_for(root, suffix)
      "#{File.join(root, *path_segments)}#{suffix}"
    end

    def gem_parts
      gem_module.split("::")
    end
  end
end
