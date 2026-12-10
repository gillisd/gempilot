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
  ##   MyGem           /home/ada/my_gem/lib/my_gem.rb
  ##   MyGem::VERSION  /home/ada/my_gem/lib/my_gem/version.rb
  ##   Object          /home/ada/my_gem/lib
  class ZeitwerkTask < Rake::TaskLib
    VALIDATE_SCRIPT = <<~RUBY.freeze
      loaders.each { |loader| loader.eager_load(force: true) }
      puts 'Zeitwerk: All files loaded successfully.'
    RUBY

    ALL_SCRIPT = <<~'RUBY'.freeze
      rows = loaders.flat_map { |loader| loader.all_expected_cpaths.to_a }.sort_by(&:last)
      width = rows.map { |_path, cpath| cpath.length }.max || 0
      rows.each { |path, cpath| puts format("%-#{width}s  %s", cpath, path) }
    RUBY

    private_constant :VALIDATE_SCRIPT, :ALL_SCRIPT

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
      task(:validate) { |task| run_with_loaders(task, VALIDATE_SCRIPT) }
    end

    def define_all_task
      desc "List every constant Zeitwerk manages and the file it expects"
      task(:all) { |task| run_with_loaders(task, ALL_SCRIPT) }
    end

    # The child prints Zeitwerk's own error; a failure here only needs to say which task failed.
    def run_with_loaders(task, script)
      begin
        GemLoaders.new(project).run(script)
      rescue Shell::CommandFailed
        abort "#{task.name} failed: see Zeitwerk's error above."
      end
    end
  end
end
