require "rake/tasklib"
require_relative "../gempilot"

module Gempilot
  ## Rake tasks for version lifecycle management.
  class VersionTask < Rake::TaskLib
    include ReleaseTasks

    attr_reader :project

    def initialize(root: Dir.pwd, project_name: nil)
      super()
      @project = Project.new(root, name: project_name)
      define_tasks
    end

    private

    def define_tasks
      define_version_tasks
      define_version_composite_tasks
      define_release_tasks(@project)
    end

    def define_version_tasks
      project = @project

      namespace :version do
        define_current_task(project)
        define_bump_task(project)
        define_commit_task(project)
        define_tag_task(project)
        define_untag_task(project)
        define_reset_task(project)
        define_revert_task(project)
      end
    end

    def define_version_composite_tasks
      desc "Bump version, commit, and tag (rake version:release[minor])"
      task "version:release", [:segment] => ["version:bump", "version:commit", "version:tag"]

      desc "Untag and reset version"
      task "version:unrelease" => ["version:untag", "version:reset"]
    end

    def define_current_task(project)
      desc "Display the current version"
      task(:current) { puts "Current version: #{project.version_value}" }
    end

    def define_bump_task(project)
      desc "Bump version (patch default; segments: major, minor, patch, tiny, dev)"
      task :bump, [:segment] do |_t, args|
        segment = (args[:segment] || :patch).to_sym
        old_version = project.version
        new_version = old_version.bump(segment)
        project.write_version!(old_version, new_version)
        sync_lockfile(project)
        project.refresh_version!
        puts "Version bumped from #{old_version.value} to #{project.version_value}"
      end
    end

    def define_commit_task(project)
      desc "Commit the version change"
      task(:commit) { project.versioning.create }
    end

    def define_tag_task(project)
      desc "Tag the current version"
      task(:tag) { project.versioning.tag }
    end

    def define_untag_task(project)
      desc "Untag the current version"
      task(:untag) { project.versioning.untag }
    end

    def define_reset_task(project)
      desc "Reset the last version bump commit"
      task :reset do
        project.versioning.reset
        project.refresh_version!
      end
    end

    def define_revert_task(project)
      desc "Revert the last version bump commit"
      task :revert do
        project.versioning.revert
        project.refresh_version!
      end
    end

    # Bundler rewrites the gem's own entry in Gemfile.lock, from the gems already installed,
    # so version:commit stages a lock that matches the new version.
    def sync_lockfile(project)
      return unless project.lockfile

      Shell.run("bundle", "lock", "--local", chdir: project.root, unbundled: true)
    end
  end
end
