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

    # Says the gem loaded and has a loader, so a question that ends the process isn't mistaken for a gem that didn't.
    LOADED = "loaded".freeze
    REPORT_LOADED = "answers.puts #{LOADED.dump}\n".freeze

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
        JSON.generate("error" => "#{e.class}: #{e.message} (#{e.backtrace&.first})")
      end
      answers.puts answer
    RUBY
    private_constant :SILENCE_STANDARD_ERROR, :ENTER_BUNDLE, :RESERVE_STANDARD_OUTPUT, :LOADED, :REPORT_LOADED,
                     :LOAD_GEM, :ANSWER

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
      script = [RESERVE_STANDARD_OUTPUT, LOAD_GEM, REPORT_LOADED, format(ANSWER, question:)]
      result = with_script(*script) { |path| Shell.capture(*command(path, arguments), **options) }
      lines = result.output.lines(chomp: true)
      raise not_loaded(result.status) unless lines.first == LOADED
      raise Error, "the question ended the process without an answer" unless lines.size == 2

      value_of(JSON.parse(lines.last))
    end

    private

    def not_loaded(status)
      Error.new("#{entry} did not load, or set up no Zeitwerk loader (exit status #{status.exitstatus})")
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

    # Arguments are absolute, because the child runs in the gem's directory.
    def command(script_path, arguments)
      [RbConfig.ruby, "-I", lib.to_s, script_path, lib.to_s, @project.require_path, *arguments]
    end

    def options
      { chdir: @project.root.realpath, env: enter_bundle? ? { "BUNDLE_GEMFILE" => gemfile.realpath.to_s } : {},
        unbundled: bundled? && !inside_bundle? }
    end

    def setup
      [(SILENCE_STANDARD_ERROR if @quiet), (ENTER_BUNDLE if enter_bundle?)].compact
    end

    # A gem with an installed bundle is loaded inside it. A caller already running in that bundle, as a rake
    # task is, hands the child its whole environment. A caller in another bundle leaves that one first. Either
    # way the user's own Bundler settings (BUNDLE_WITHOUT, say) reach the child. Without a lockfile there is no
    # bundle to enter, and resolving one would write a Gemfile.lock.
    def enter_bundle?
      gemfile.exist? && @project.root.join("Gemfile.lock").exist? && !inside_bundle?
    end

    def inside_bundle?
      current = Pathname(ENV.fetch("BUNDLE_GEMFILE", ""))
      bundled? && gemfile.exist? && current.file? && current.realpath == gemfile.realpath
    end

    # Whether this process runs in a bundle at all. Bundler marks one with BUNDLER_SETUP, and older versions
    # only by requiring bundler/setup through RUBYOPT.
    def bundled?
      ENV.key?("BUNDLER_SETUP") || ENV.fetch("RUBYOPT", "").include?("bundler/setup")
    end

    def gemfile = @project.root.join("Gemfile")

    def entry = @project.entry_file.relative_path_from(@project.root)

    def lib = @project.lib.realpath
  end
end
