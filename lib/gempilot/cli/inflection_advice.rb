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
      EXPECTED_CONSTANT_SCRIPT = <<~RUBY.freeze
        path = File.realpath(arguments.fetch(0))
        puts loaders.flat_map { |loader| loader.all_expected_cpaths.to_a }
                    .find { |file, _constant| File.realpath(file) == path }&.last
      RUBY
      private_constant :EXPECTED_CONSTANT_SCRIPT

      def initialize(constant, project)
        @constant = constant
        @project = project
      end

      ## The advice to print, one line per element; empty when the loader already reads the file as the constant.
      def lines
        expected = expected_constant
        return unverified_lines unless expected
        return [] if expected == @constant.qualified

        ["Zeitwerk expects #{@constant.lib_path} to define #{expected}, not #{@constant.qualified}.",
         *inflection_lines(@constant.inflections(expected), "Add to your loader:")]
      end

      private

      def unverified_lines
        inflections = @constant.inflections
        return [] if inflections.empty?

        ["Could not load #{@project.name} to ask its loader how it reads #{@constant.lib_path}.",
         *inflection_lines(inflections, "Zeitwerk's default inflector needs these, unless your loader has them:")]
      end

      def inflection_lines(inflections, heading)
        return [] if inflections.empty?

        [heading, *inflections.map { |file, name| %(  loader.inflector.inflect("#{file}" => "#{name}")) }]
      end

      # The constant the gem's own loader expects in the file, or nil when the gem can't be loaded to ask.
      def expected_constant
        result = gem_loaders.capture(EXPECTED_CONSTANT_SCRIPT, @constant.lib_path)
        result.output.strip.then { it unless it.empty? } if result.success?
      end

      # A gem with a Gemfile is loaded inside its own bundle, the way its rake tasks load it.
      def gem_loaders
        return GemLoaders.new(@project) unless @project.root.join("Gemfile").exist?

        GemLoaders.new(@project, ruby: %w[bundle exec ruby], unbundled: true)
      end
    end
  end
end
