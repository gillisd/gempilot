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

    ## File names that Zeitwerk reads as a different constant, mapped to the
    ## constant they hold. +expected+ is the constant the gem's loader expects for the file; without it, the
    ## comparison is against Zeitwerk's default inflector, with the gem module taken as already handled.
    ##
    ##   constant = Gempilot::GemConstant.new(input: "API::HTMLParser", gem_module: "MyGem", require_path: "my_gem")
    ##   constant.inflections                            # => {"api" => "API", "html_parser" => "HTMLParser"}
    ##   constant.inflections("MyGem::API::HtmlParser")  # => {"html_parser" => "HTMLParser"}
    def inflections(expected = default_constant)
      expected_parts = expected.split("::")
      return {} unless expected_parts.size == parts.size

      path_segments.zip(parts, expected_parts)
                   .reject { |_file, name, expected_name| name == expected_name }
                   .to_h { |file, name, _expected_name| [file, name] }
    end

    private

    def default_constant
      inflector = Zeitwerk::Inflector.new
      (shared_parts + own_parts.map { inflector.camelize(it.underscore, nil) }).join("::")
    end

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

    def own_parts
      parts.drop(shared_parts.size)
    end

    def path_segments
      gem_segments = require_path.split("/")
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
