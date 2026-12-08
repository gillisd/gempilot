module Gempilot
  class CLI
    ## Tells whether a newly generated constant needs an inflection rule, by
    ## asking the gem's own Zeitwerk loader and its inflector how they read the file.
    ##
    ##   constant = Gempilot::GemConstant.new(input: "HTMLParser", gem_module: "MyGem", require_path: "my_gem")
    ##   Gempilot::CLI::InflectionAdvice.new(constant, Gempilot::Project.new).lines
    ##   # => ["Zeitwerk expects lib/my_gem/html_parser.rb to define MyGem::HtmlParser, not MyGem::HTMLParser.",
    ##   #     "Add to your loader:",
    ##   #     "  loader.inflector.inflect(\"html_parser\" => \"HTMLParser\")"]
    class InflectionAdvice
      # What the loader that manages the file expects it to define, and each of the constant's own file names
      # that the loader's inflector camelizes to something else. Each name is paired with its file first; a
      # collapsed directory adds nothing to the constant, so its pair is dropped. Nil when no loader manages the file.
      EXPECTED_AND_INFLECTIONS = <<~RUBY.freeze
        file = Pathname(arguments.fetch(0))
        names = arguments.drop(1)
        loader = loaders.find { |candidate| candidate.cpath_expected_at(file) }
        loader && {
          "expected" => loader.cpath_expected_at(file),
          "inflections" => file.ascend.first(names.size).zip(names.reverse)
                               .reject { |path, _| loader.cpath_expected_at(path) == loader.cpath_expected_at(path.parent) }
                               .map { |path, name| [path.basename(".rb").to_s, path.to_s, name] }
                               .reject { |basename, path, name| loader.inflector.camelize(basename, path) == name }
                               .to_h { |basename, _path, name| [basename, name] }
        }
      RUBY
      private_constant :EXPECTED_AND_INFLECTIONS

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
        begin
          answer = ask_loader
        rescue GemLoaders::Error => e
          return ["Could not ask how Zeitwerk reads #{@constant.lib_path}: #{e.message}. " \
                  "Run `rake zeitwerk:validate` to check it."]
        end
        return [] unless answer && answer.fetch("expected") != @constant.qualified

        ["Zeitwerk expects #{@constant.lib_path} to define #{answer.fetch("expected")}, not #{@constant.qualified}.",
         *inflection_lines(answer.fetch("inflections"))]
      end

      private

      def inflection_lines(inflections)
        return [] if inflections.empty?

        ["Add to your loader:", *inflections.map { |file, name| %(  loader.inflector.inflect("#{file}" => "#{name}")) }]
      end

      def ask_loader
        GemLoaders.new(@project, quiet: true).ask(EXPECTED_AND_INFLECTIONS, file.to_s, *@constant.own_parts)
      end

      def file
        @project.root.join(@constant.lib_path).realpath
      end
    end
  end
end
