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
      ANSWER = /^#{MARKER}(.*)$/

      # Zeitwerk's own answer, on a marked line so anything the gem prints while loading is ignored.
      EXPECTED_CONSTANT_SCRIPT = <<~RUBY.freeze
        expected = loaders.filter_map { |loader| loader.cpath_expected_at(arguments.fetch(0)) }.first
        puts "", "#{MARKER}\#{expected}"
      RUBY
      private_constant :MARKER, :ANSWER, :EXPECTED_CONSTANT_SCRIPT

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
        return [could_not_ask] unless expected
        return [] if expected.empty? || expected == @constant.qualified

        ["Zeitwerk expects #{@constant.lib_path} to define #{expected}, not #{@constant.qualified}.",
         *inflection_lines(@constant.inflections(expected))]
      end

      private

      def inflection_lines(inflections)
        return [] if inflections.empty?

        ["Add to your loader:", *inflections.map { |file, name| %(  loader.inflector.inflect("#{file}" => "#{name}")) }]
      end

      def could_not_ask
        "Could not ask #{@project.name}'s Zeitwerk loader how it reads #{@constant.lib_path}: " \
          "the gem did not load, or has no loader. Run `rake zeitwerk:validate` to check it."
      end

      # The constant the gem's own loader expects in the file: empty when no loader manages the file, nil when
      # the loader can't be asked.
      def expected_constant
        gem_loaders.capture(EXPECTED_CONSTANT_SCRIPT, file.to_s).output[ANSWER, 1]
      end

      def file
        @project.root.join(@constant.lib_path).realpath
      end

      # A gem with an installed bundle is loaded inside it, the way its rake tasks load it. Without a lockfile
      # there is no bundle to load, and resolving one here would write a Gemfile.lock into the gem.
      def gem_loaders
        GemLoaders.new(@project, bundled: @project.root.join("Gemfile.lock").exist?, quiet: true)
      end
    end
  end
end
