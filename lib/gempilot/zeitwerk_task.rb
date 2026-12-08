require "rake/tasklib"
require_relative "../gempilot"

module Gempilot
  ## Rake tasks that check and list what a gem's Zeitwerk loaders manage.
  ## +zeitwerk:validate+ loads every file and fails if one doesn't define the
  ## constant its name promises; +zeitwerk:all+ lists each constant and its file.
  ##
  ##   # Rakefile
  ##   require "gempilot/zeitwerk_task"
  ##   Gempilot::ZeitwerkTask.new
  ##
  ##   $ rake zeitwerk:all
  ##   MyGem           /home/ada/my_gem/lib/my_gem
  ##   MyGem::VERSION  /home/ada/my_gem/lib/my_gem/version.rb
  class ZeitwerkTask < Rake::TaskLib
    # Child-process preamble: loads the gem, then collects the loaders rooted at or below its lib directory.
    LOADERS_SCRIPT = <<~'RUBY'.freeze
      lib, require_path = ARGV
      require require_path
      under_lib = ->(dir) { File.realpath(dir).then { |real| real == lib || real.start_with?("#{lib}/") } }
      all_loaders = defined?(Zeitwerk::Loader) ? ObjectSpace.each_object(Zeitwerk::Loader).to_a : []
      loaders = all_loaders.select { |loader| loader.dirs.any?(&under_lib) }
      abort "Zeitwerk: no loader has a root directory under #{lib}" if loaders.empty?
    RUBY

    VALIDATE_SCRIPT = <<~RUBY.freeze
      loaders.each { |loader| loader.eager_load(force: true) }
      puts 'Zeitwerk: All files loaded successfully.'
    RUBY

    ALL_SCRIPT = <<~'RUBY'.freeze
      rows = loaders.flat_map { |loader| loader.all_expected_cpaths.to_a }.sort_by(&:last)
      width = rows.map { |_path, cpath| cpath.length }.max || 0
      rows.each { |path, cpath| puts format("%-#{width}s  %s", cpath, path) }
    RUBY

    attr_reader :project

    def initialize(root: Dir.pwd)
      super()
      @project = Project.new(root)
      define_tasks
    end

    private

    def define_tasks
      namespace :zeitwerk do
        define_validate_task
        define_all_task
      end
    end

    def define_validate_task
      desc "Verify all files follow Zeitwerk naming conventions"
      task(:validate) { run_with_loaders(VALIDATE_SCRIPT) }
    end

    def define_all_task
      desc "List every constant Zeitwerk manages and the file it expects"
      task(:all) { run_with_loaders(ALL_SCRIPT) }
    end

    def run_with_loaders(script)
      Shell.run(RbConfig.ruby, "-I", lib, "-e", LOADERS_SCRIPT + script, lib, project.require_path)
    end

    def lib = project.lib.realpath.to_s
  end
end
