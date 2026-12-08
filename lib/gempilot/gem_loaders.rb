module Gempilot
  ## Runs Ruby in a child process with a gem required and its Zeitwerk loaders
  ## in +loaders+. A loader is the gem's when one of its root directories is the gem's +lib+ or lies below it.
  ##
  ##   project = Gempilot::Project.new("/home/ada/html_utils")
  ##   Gempilot::GemLoaders.new(project).capture("puts loaders.flat_map(&:dirs)").output
  ##   # => "/home/ada/html_utils/lib\n"
  class GemLoaders
    PREAMBLE = <<~'RUBY'.freeze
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
    private_constant :PREAMBLE

    ## +bundled+ loads the gem inside its own bundle, for callers that aren't already running in it.
    ## +quiet+ discards what the child writes to standard error.
    ##
    ##   Gempilot::GemLoaders.new(project, bundled: true, quiet: true).capture("puts loaders.size").output
    ##   # => "1\n"
    def initialize(project, bundled: false, quiet: false)
      @project = project
      @bundled = bundled
      @quiet = quiet
    end

    ## Runs +script+, streaming its output. The script reads extra +arguments+ from +arguments+.
    ## Raises Shell::CommandFailed if the gem can't be loaded, has no loader, or the script fails.
    ##
    ##   Gempilot::GemLoaders.new(project).run("puts loaders.size")
    ##   # 1
    ##   # => #<data Gempilot::Shell::Status exitstatus=0, success=true>
    def run(script, *arguments)
      Shell.run(*command(script, arguments), env:, unbundled: @bundled)
    end

    ## Runs +script+ and returns its output and status. Never raises.
    ##
    ##   result = Gempilot::GemLoaders.new(project).capture("puts loaders.size")
    ##   result.output   # => "1\n"
    ##   result.success? # => true
    def capture(script, *arguments)
      Shell.capture(*command(script, arguments), env:, unbundled: @bundled)
    end

    private

    # A bundled child starts from PATH's ruby, so it honours the gem's own Ruby version like `bundle exec` does.
    def command(script, arguments)
      [@bundled ? "ruby" : RbConfig.ruby, "-I", lib.to_s, "-e", setup + PREAMBLE + script,
       lib.to_s, @project.require_path, *arguments]
    end

    def setup
      [("$stderr.reopen(IO::NULL)" if @quiet), ("require 'bundler/setup'" if @bundled)].compact.join("\n").concat("\n")
    end

    def env
      @bundled ? { "BUNDLE_GEMFILE" => @project.root.join("Gemfile").realpath.to_s } : {}
    end

    def lib = @project.lib.realpath
  end
end
