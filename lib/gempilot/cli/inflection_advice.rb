module Gempilot
  class CLI
    ## Tells whether a newly generated constant needs an inflection rule, by
    ## asking the gem's own Zeitwerk loader which constant it expects in the file.
    ##
    ##   constant = Gempilot::GemConstant.new(input: "HTMLParser", gem_module: "MyGem", require_path: "my_gem")
    ##   Gempilot::CLI::InflectionAdvice.new(constant, Gempilot::Project.new).lines
    ##   # => ["Zeitwerk expects lib/my_gem/html_parser.rb to define MyGem::HtmlParser, not MyGem::HTMLParser.",
    ##   #     "Add to your loader:",
    ##   #     "  loader.inflector.inflect(\"html_parser\" => \"HTMLParser\")"]
    class InflectionAdvice
      MARKER = "gempilot-expected-constant=".freeze

      # Prints the constant on a marked line, so anything the gem itself prints while loading is ignored.
      EXPECTED_CONSTANT_SCRIPT = <<~RUBY.freeze
        path = Pathname(arguments.fetch(0)).realpath
        expected = loaders.flat_map { |loader| loader.all_expected_cpaths.to_a }
                          .find { |file, _constant| Pathname(file).realpath == path }&.last
        puts "", "#{MARKER}\#{expected}"
      RUBY
      EXPECTED_CONSTANT_LINE = /^#{MARKER}(.*)$/
      private_constant :MARKER, :EXPECTED_CONSTANT_SCRIPT, :EXPECTED_CONSTANT_LINE

      def initialize(constant, project)
        @constant = constant
        @project = project
      end

      ## The advice to print, one line per element. Empty when the loader
      ## already reads the file as the constant, or doesn't manage the file at all.
      ##
      ##   Gempilot::CLI::InflectionAdvice.new(constant, project).lines
      ##   # => []
      def lines
        expected = expected_constant
        return unverified_lines unless expected
        return [] if expected.empty? || expected == @constant.qualified

        ["Zeitwerk expects #{@constant.lib_path} to define #{expected}, not #{@constant.qualified}.",
         *remedy_lines(expected)]
      end

      private

      def remedy_lines(expected)
        inflections = @constant.inflections(expected)
        return inflection_lines(inflections, "Add to your loader:") unless inflections.empty?

        renamespaced_lines(expected.split("::"))
      end

      # The loader puts the file in another namespace (a collapsed directory, say), so no inflection of the
      # path can match. The file's own name may still need one.
      def renamespaced_lines(expected_parts)
        wanted = [*expected_parts[...-1], @constant.name].join("::")
        lines = ["Your loader maps that directory to a different namespace; define #{wanted} in that file instead."]
        return lines if expected_parts.last == @constant.name

        file = Pathname(@constant.lib_path).basename(".rb").to_s
        lines + inflection_lines({ file => @constant.name }, "And add to your loader:")
      end

      def unverified_lines
        inflections = @constant.inflections
        return [] if inflections.empty?

        ["Could not ask #{@project.name}'s Zeitwerk loader how it reads #{@constant.lib_path}: " \
         "the gem did not load, or has no loader. Run `rake zeitwerk:validate` to see why.",
         *inflection_lines(inflections, "Zeitwerk's default inflector needs these, unless your loader has them:")]
      end

      def inflection_lines(inflections, heading)
        [heading, *inflections.map { |file, name| %(  loader.inflector.inflect("#{file}" => "#{name}")) }]
      end

      # The constant the gem's own loader expects in the file: empty when no loader manages the file, nil when
      # the loader can't be asked.
      def expected_constant
        gem_loaders.capture(EXPECTED_CONSTANT_SCRIPT, @constant.lib_path).output[EXPECTED_CONSTANT_LINE, 1]
      end

      # A gem with an installed bundle is loaded inside it, the way its rake tasks load it. Without a lockfile
      # there is no bundle to load, and resolving one here would write a Gemfile.lock into the gem.
      def gem_loaders
        GemLoaders.new(@project, bundled: @project.root.join("Gemfile.lock").exist?, quiet: true)
      end
    end
  end
end
