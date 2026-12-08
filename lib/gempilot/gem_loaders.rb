require "json"
require "tempfile"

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

    SILENCE_STANDARD_ERROR = "$stderr.reopen(IO::NULL)\n".freeze
    ENTER_BUNDLE = "require 'bundler/setup'\n".freeze

    # Keeps standard output for the answer alone; whatever the gem prints while loading goes to standard error.
    RESERVE_STANDARD_OUTPUT = "answers = $stdout.dup\n$stdout.reopen($stderr)\n".freeze

    LOAD_GEM = <<~'RUBY'.freeze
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

    ANSWER = <<~'RUBY'.freeze
      answer = begin
        JSON.generate("value" => begin
          %<question>s
        end)
      rescue ScriptError, StandardError => e
        JSON.generate("error" => "#{e.class}: #{e.message}")
      end
      answers.puts answer
    RUBY
    private_constant :SILENCE_STANDARD_ERROR, :ENTER_BUNDLE, :RESERVE_STANDARD_OUTPUT, :LOAD_GEM, :ANSWER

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
      with_script(LOAD_GEM, script) { |path| Shell.run(*command(path, arguments), **options) }
    end

    ## Evaluates +question+, a Ruby expression, and returns its value. Extra
    ## arguments reach the expression as +arguments+. Raises Error if it can't be answered.
    ##
    ##   Gempilot::GemLoaders.new(project).ask("loaders.first.cpath_expected_at(arguments.fetch(0))", "lib/html_utils")
    ##   # => "HTMLUtils"
    def ask(question, *arguments)
      output = with_script(RESERVE_STANDARD_OUTPUT, LOAD_GEM, format(ANSWER, question:)) do |path|
        Shell.capture(*command(path, arguments), **options).output
      end
      value_of(parse(output))
    end

    private

    def parse(output)
      begin
        JSON.parse(output)
      rescue JSON::ParserError
        raise Error, "#{@project.name} did not load, or has no Zeitwerk loader"
      end
    end

    def value_of(answer)
      answer.fetch("value") { raise Error, answer.fetch("error") }
    end

    # The script goes to the child as a file, so a failed command names a short path instead of its whole source.
    def with_script(*parts)
      Tempfile.create(["gempilot", ".rb"]) do |file|
        file.write(*setup, *parts)
        file.flush
        yield file.path
      end
    end

    def setup
      [(SILENCE_STANDARD_ERROR if @quiet), (ENTER_BUNDLE if bundled?)].compact
    end

    # A bundled child starts from PATH's ruby in the gem's directory, so a version manager picks the gem's Ruby.
    def command(script_path, arguments)
      [bundled? ? "ruby" : RbConfig.ruby, "-I", lib.to_s, script_path, lib.to_s, @project.require_path, *arguments]
    end

    def options
      { chdir: @project.root.realpath, env: bundled? ? { "BUNDLE_GEMFILE" => gemfile.realpath.to_s } : {},
        unbundled: bundled? }
    end

    # The gem is loaded inside its own bundle when it has an installed one. Without a lockfile there is no
    # bundle to load, and resolving one here would write a Gemfile.lock into the gem.
    def bundled?
      gemfile.exist? && @project.root.join("Gemfile.lock").exist?
    end

    def gemfile = @project.root.join("Gemfile")

    def lib = @project.lib.realpath
  end
end
