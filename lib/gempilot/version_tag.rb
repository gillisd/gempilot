module Gempilot
  ## Manages git operations for version releases. Given the gem's Gemfile.lock, a bump commit
  ## and its reset take the lock along with the version file whenever git tracks it.
  ##
  ##   Gempilot::VersionTag.new(project.version, lockfile: project.lockfile).create
  ##
  ##   $ git show --name-only --format=%s HEAD
  ##   Bump version to 1.2.4
  ##
  ##   Gemfile.lock
  ##   lib/my_gem/version.rb
  class VersionTag
    ## Commit-message prefix written for a version bump; the guard below
    ## matches on it, so the two must stay in sync.
    BUMP_MESSAGE_PREFIX = "Bump version to ".freeze

    attr_reader :version, :lockfile

    def initialize(version, lockfile: nil)
      @version = version
      @lockfile = lockfile
    end

    def create
      staging_clean = Shell.capture("git", "diff", "--staged", "--quiet").success?
      raise "Cannot proceed, staging area must be clean" unless staging_clean

      Shell.run("git", "add", *bump_paths)
      Shell.run("git", "commit", "-m", "#{BUMP_MESSAGE_PREFIX}#{version.value}")
    end

    def tag
      assert_last_commit_is_bump!
      Shell.run("git", "tag", version.tag)
    end

    def untag
      assert_last_commit_is_bump!
      Shell.run("git", "tag", "--delete", version.tag)
    end

    def reset
      assert_last_commit_is_bump!
      Shell.run("git", "reset", "--quiet", "--mixed", "HEAD~1")
      Shell.run("git", "restore", *bump_paths)
    end

    def revert
      assert_last_commit_is_bump!
      Shell.run("git", "revert", "HEAD", "--no-edit")
    end

    private

    # The version file, and the Gemfile.lock when git tracks it: an ignored one can't be added.
    def bump_paths
      tracked = lockfile && Shell.capture("git", "ls-files", "--error-unmatch", lockfile.to_s).success?
      [version.path.to_s, *(lockfile.to_s if tracked)]
    end

    def assert_last_commit_is_bump!
      result = Shell.capture("git", "log", "-1", "--pretty=%B")
      raise "Failed to read last commit message" unless result.success?

      bump = result.output.strip.start_with?(BUMP_MESSAGE_PREFIX)
      raise "Last commit does not appear to be a version bump." unless bump
    end
  end
end
