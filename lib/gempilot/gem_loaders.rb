module Gempilot
  ## Runs Ruby in a child process with a gem required and its Zeitwerk loaders
  ## in +loaders+. A loader is the gem's when one of its root directories is the gem's +lib+ or lies below it.
  ##
  ##   project = Gempilot::Project.new("/home/ada/html_utils")
  ##   Gempilot::GemLoaders.new(project).capture("puts loaders.flat_map(&:dirs)").output
  ##   # => "/home/ada/html_utils/lib\n"
  class GemLoaders
    PREAMBLE = <<~'RUBY'.freeze
      lib, require_path, *arguments = ARGV.shift(ARGV.size)
      require require_path
      under_lib = lambda do |dir|
        File.exist?(dir) && File.realpath(dir).then { |real| real == lib || real.start_with?("#{lib}/") }
      end
      loaders = []
      registered = defined?(Zeitwerk::Registry) ? Zeitwerk::Registry.loaders : []
      registered.each { |loader| loaders << loader if loader.dirs.any?(&under_lib) }
      abort "Zeitwerk: no loader has a root directory under #{lib}" if loaders.empty?
    RUBY
    private_constant :PREAMBLE

    ## +ruby+ is the command that starts Ruby; +unbundled+ runs it outside the current bundle.
    def initialize(project, ruby: [RbConfig.ruby], unbundled: false)
      @project = project
      @ruby = ruby
      @unbundled = unbundled
    end

    ## Runs +script+, streaming its output. The script reads extra +arguments+ from +arguments+.
    ## Raises Shell::CommandFailed if the gem can't be loaded, has no loader, or the script fails.
    ##
    ##   Gempilot::GemLoaders.new(project).run("loaders.each(&:eager_load)")
    def run(script, *arguments)
      Shell.run(*command(script, arguments), unbundled: @unbundled)
    end

    ## Runs +script+ and returns its output and status. Never raises.
    ##
    ##   result = Gempilot::GemLoaders.new(project).capture("puts loaders.size")
    ##   result.output   # => "1\n"
    ##   result.success? # => true
    def capture(script, *arguments)
      Shell.capture(*command(script, arguments), unbundled: @unbundled)
    end

    private

    def command(script, arguments)
      [*@ruby, "-I", lib, "-e", PREAMBLE + script, lib, @project.require_path, *arguments]
    end

    def lib = @project.lib.realpath.to_s
  end
end
