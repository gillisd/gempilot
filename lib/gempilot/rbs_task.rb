require "rake/clean"
require "rake/tasklib"
require_relative "../gempilot"

module Gempilot
  ## Defines rake tasks that install and validate a gem's RBS collection. +rake setup+
  ## adds the stdlib the gem's +lib/+ and +exe/+ code requires to +rbs_collection.yaml+
  ## and removes plain stdlib entries nothing requires; entries for other gems, or with a
  ## key besides +name+, stay.
  ##
  ##   # Rakefile
  ##   require "gempilot/rbs_task"
  ##   Gempilot::RBSTask.new(stdlib_exclude: ["lib/generators/**/templates/**/*.rb"])
  ##
  ##   # lib/my_gem.rb
  ##   require "json"
  ##
  ##   $ rake setup
  ##   created: /path/to/my_gem/rbs_collection.yaml
  ##   Added json to rbs_collection.yaml
  ##   ...
  ##   It's done! 16 gems' RBSs now installed.
  class RBSTask < Rake::TaskLib
    attr_reader :root

    def initialize(root: Dir.pwd, stdlib_exclude: [])
      super()
      @root = Pathname(root)
      @stdlib_exclude = stdlib_exclude
      define_tasks
    end

    def collection_yaml = root / "rbs_collection.yaml"

    def collection_dir = root / ".gem_rbs_collection"

    private

    def define_tasks
      namespace :rbs do
        define_setup_task
        define_clobber_task
        define_validate_task
        define_stdlib_task
        namespace(:collection) { define_collection_tasks }
      end
      define_top_level_hooks
    end

    def define_top_level_hooks
      desc "Prepare the development environment" unless Rake::Task.task_defined?(:setup)
      task setup: ["rbs:setup"]
      task clobber: ["rbs:clobber"]
    end

    def define_setup_task
      desc "Sync rbs_collection.yaml with the stdlib the gem requires, then install the collection"
      task setup: ["rbs:stdlib", "rbs:collection:install"]
    end

    def define_stdlib_task
      yaml = collection_yaml
      desc "Sync rbs_collection.yaml with the stdlib the gem's code requires"
      task(stdlib: ["rbs:collection:init"]) { sync_stdlib(yaml) }
    end

    def sync_stdlib(yaml)
      stdlib = RBSStdlib.new
      required = StdlibRequires.new(root, stdlib:, exclude: @stdlib_exclude).names
      added, removed = RBSCollection.new(yaml).sync_stdlib(required, stdlib:)
      added.each { puts "Added #{it} to #{yaml.basename}" }
      removed.each { puts "Removed #{it} from #{yaml.basename}: #{removal_reason(stdlib, it)}" }
    end

    def removal_reason(stdlib, name)
      return "rbs no longer ships it as stdlib" if stdlib.retired?(name)

      scope = @stdlib_exclude.empty? ? "lib/ or exe/" : "lib/ or exe/ outside stdlib_exclude"
      "no Ruby file in #{scope} requires it"
    end

    def define_clobber_task
      dir = collection_dir
      desc "Remove the installed rbs collection"
      task(:clobber) { rm_rf dir }
    end

    def define_validate_task
      desc "Validate sig/ against the installed collection"
      task(validate: ["rbs:setup"]) { rbs("-I", "sig", "validate") }
    end

    def define_collection_tasks
      define_init_task
      define_collection_command_task(:install, "Install the gem RBS files the collection lists",
                                     ["rbs:collection:init"])
      define_collection_command_task(:update, "Re-resolve the collection and rewrite rbs_collection.lock.yaml")
    end

    def define_init_task
      file(collection_yaml) { rbs_collection "init" }
      desc "Write rbs_collection.yaml if it is missing"
      task init: [collection_yaml]
    end

    def define_collection_command_task(name, description, prerequisites = [])
      desc description
      task(name => prerequisites) { rbs_collection name.to_s }
    end

    def rbs_collection(subcommand)
      rbs("collection", subcommand)
    end

    def rbs(*args)
      Shell.run("bundle", "exec", "rbs", "--collection", collection_yaml.to_s, *args, chdir: root)
    end
  end
end
