require "json"

module Gempilot
  ## Runs Ruby in a child process with a gem required and its Zeitwerk loaders
  ## in +loaders+. A loader is the gem's when one of its root directories is the gem's +lib+ or lies below it.
  ##
  ##   project = Gempilot::Project.new("/home/ada/html_utils")
  ##   Gempilot::GemLoaders.new(project).ask("loaders.flat_map(&:dirs)")
  ##   # => ["/home/ada/html_utils/lib"]
  class GemLoaders
    ## Raised when a gem's loaders can't answer: the gem didn't load, has no loader, or the question failed.
    class Error < Gempilot::Error; end

    PREAMBLE = <<~'RUBY'.freeze
      require "json"
      require "pathname"
      lib, require_path, *arguments = ARGV.shift(ARGV.size)
      lib = Pathname(lib)
      require require_path
      under_lib = ->(dir) { Pathname(dir).then { |root| root.exist? && root.realpath.ascend.include?(lib) } }
      loaders = []
      registered = defined?(Zeitwerk::Registry) ? Zeitwerk::Registry.loaders : []
      registered.each { |loader| loaders << loader if loader.dirs.any?(&under_lib) }
      abort "Zeitwerk: no loader has a root directory under #{lib}" if loaders.empty?
    RUBY

    # Prints the question's value as JSON on a line of its own, so whatever the gem prints while loading is ignored.
    ANSWER = "gempilot-answer=".freeze
    QUESTION = <<~RUBY.freeze
      answer = begin
        { "value" => begin
          %<question>s
        end }
      rescue ScriptError, StandardError => e
        { "error" => "\#{e.class}: \#{e.message}" }
      end
      puts "", "#{ANSWER}\#{JSON.generate(answer)}"
    RUBY
    private_constant :PREAMBLE, :ANSWER, :QUESTION

    ## +quiet+ discards what the child writes to standard error.
    ##
    ##   Gempilot::GemLoaders.new(project, quiet: true).ask("loaders.size")
    ##   # => 1
    def initialize(project, quiet: false)
      @project = project
      @quiet = quiet
    end

    ## Runs +script+, streaming its output. Extra arguments reach the script as +arguments+.
    ## Raises Shell::CommandFailed if the gem can't be loaded, has no loader, or the script fails.
    ##
    ##   Gempilot::GemLoaders.new(project).run("puts loaders.size")
    ##   # 1
    ##   # => #<data Gempilot::Shell::Status exitstatus=0, success=true>
    def run(script, *arguments)
      Shell.run(*command(script, arguments), env:, unbundled: bundled?)
    end

    ## Evaluates +question+, a Ruby expression, and returns its value. Extra
    ## arguments reach the expression as +arguments+. Raises Error if it can't be answered.
    ##
    ##   Gempilot::GemLoaders.new(project).ask("loaders.first.cpath_expected_at(arguments.fetch(0))", "lib/html_utils")
    ##   # => "HTMLUtils"
    def ask(question, *arguments)
      script = format(QUESTION, question:)
      output = Shell.capture(*command(script, arguments), env:, unbundled: bundled?).output
      answer = output.lines(chomp: true).rfind { it.start_with?(ANSWER) }
      raise Error, "#{@project.name} did not load, or has no Zeitwerk loader" unless answer

      value_of(JSON.parse(answer.delete_prefix(ANSWER)))
    end

    private

    def value_of(answer)
      answer.fetch("value") { raise Error, answer.fetch("error") }
    end

    # A bundled child starts from PATH's ruby, so it honours the gem's own Ruby version like `bundle exec` does.
    def command(script, arguments)
      [bundled? ? "ruby" : RbConfig.ruby, "-I", lib.to_s, "-e", setup + PREAMBLE + script,
       lib.to_s, @project.require_path, *arguments]
    end

    def setup
      [("$stderr.reopen(IO::NULL)" if @quiet), ("require 'bundler/setup'" if bundled?)].compact.join("\n").concat("\n")
    end

    def env
      bundled? ? { "BUNDLE_GEMFILE" => gemfile.realpath.to_s } : {}
    end

    # The gem is loaded inside its own bundle when it has an installed one and this process isn't already in it,
    # the way a rake task is. Without a lockfile there is no bundle to load, and resolving one would write it.
    def bundled?
      gemfile.exist? && @project.root.join("Gemfile.lock").exist? && !inside_bundle?
    end

    def inside_bundle?
      ENV["BUNDLE_GEMFILE"].then { it && Pathname(it).exist? && Pathname(it).realpath == gemfile.realpath }
    end

    def gemfile = @project.root.join("Gemfile")

    def lib = @project.lib.realpath
  end
end
