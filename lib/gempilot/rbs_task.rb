require "rake/clean"
require "rake/tasklib"
require_relative "../gempilot"

module Gempilot
  ## Defines rake tasks that install and validate a gem's RBS collection. +rake setup+
  ## lists the stdlib the gem's +lib/+ and +exe/+ code requires in +rbs_collection.yaml+, once
  ## each, and removes plain entries for stdlib that rbs has retired (such as +logger+, even when
  ## the gem requires it). +rake rbs:stdlib:prune+ also removes plain entries for stdlib that
  ## nothing requires. Entries for other gems or with a key besides +name+ stay, and so do the
  ## file's other settings. A file that needs a change is written whole, without its comments.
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

    attr_reader :stdlib_exclude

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
      desc "Sync rbs_collection.yaml with the stdlib the gem's code requires"
      task(stdlib: ["rbs:collection:init"]) { sync_stdlib }
      namespace(:stdlib) { define_prune_task }
    end

    def define_prune_task
      desc "Remove stdlib from rbs_collection.yaml that the gem's code no longer requires"
      task(prune: ["rbs:collection:init"]) { sync_stdlib(prune: true) }
    end

    def sync_stdlib(prune: false)
      requires = GemRequires.new(root, exclude: stdlib_exclude)
      sync = StdlibSync.new(RBSCollection.new(collection_yaml), requires:, stdlib: RBSStdlib.new, prune:)
      begin
        sync.call.each { puts it }
      rescue RBSStdlib::Unsupported => e
        warn "Skipped rbs:stdlib: #{e.message}"
      end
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
      define_install_task
      define_collection_command_task(:update, "Re-resolve the collection and rewrite rbs_collection.lock.yaml")
    end

    # rbs installs a lock the bundle has moved on from without the stale gems' dependencies, and
    # exits 0, so the lock is checked first.
    def define_install_task
      lock = RBSCollection::Lock.new(root / "rbs_collection.lock.yaml")
      desc "Install the gem RBS files the collection lists"
      task(install: ["rbs:collection:init"]) do
        lock.verify
        rbs_collection "install"
      end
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
