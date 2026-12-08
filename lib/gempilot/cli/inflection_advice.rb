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
        path = File.realpath(arguments.fetch(0))
        expected = loaders.flat_map { |loader| loader.all_expected_cpaths.to_a }
                          .find { |file, _constant| File.realpath(file) == path }&.last
        puts "#{MARKER}\#{expected}"
      RUBY
      private_constant :MARKER, :EXPECTED_CONSTANT_SCRIPT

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

        ["Your loader maps that directory to a different namespace; define #{expected} in that file instead."]
      end

      def unverified_lines
        inflections = @constant.inflections
        return [] if inflections.empty?

        ["Could not load #{@project.name} to ask its loader how it reads #{@constant.lib_path}. " \
         "Run `rake zeitwerk:validate` to see why.",
         *inflection_lines(inflections, "Zeitwerk's default inflector needs these, unless your loader has them:")]
      end

      def inflection_lines(inflections, heading)
        [heading, *inflections.map { |file, name| %(  loader.inflector.inflect("#{file}" => "#{name}")) }]
      end

      # The constant the gem's own loader expects in the file: empty when no loader manages the file, nil when
      # the gem can't be loaded to ask.
      def expected_constant
        gem_loaders.capture(EXPECTED_CONSTANT_SCRIPT, @constant.lib_path)
                   .output.lines(chomp: true)
                   .filter_map { it.delete_prefix(MARKER) if it.start_with?(MARKER) }.last
      end

      # A gem with a Gemfile is loaded inside its own bundle, the way its rake tasks load it.
      def gem_loaders
        GemLoaders.new(@project, bundled: @project.root.join("Gemfile").exist?, quiet: true)
      end
    end
  end
end
