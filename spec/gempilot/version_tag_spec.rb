require "spec_helper"

DIRTY_STAGING_ERROR = /staging area must be clean/
NOT_A_BUMP_ERROR = /does not appear to be a version bump/

RSpec.describe Gempilot::VersionTag do
  include GitHelpers

  let(:version_path) { Pathname("lib/my_gem/version.rb") }
  let(:version_value) { "1.0.0" }
  let(:version) { Gempilot::Project::Version.new(path: version_path, value: version_value) }

  subject(:version_tag) { described_class.new(version) }

  around do |example|
    Dir.mktmpdir("version_tag_spec") do |tmpdir|
      Dir.chdir(tmpdir) do
        example.run
      end
    end
  end

  before do
    git("init", "--quiet", ".")
    git("config", "user.email", "test@test.com")
    git("config", "user.name", "Test")
    FileUtils.mkdir_p("lib/my_gem")
    File.write(version_path.to_s, "module MyGem\n  VERSION = \"#{version_value}\".freeze\nend\n")
  end

  describe "#create" do
    context "when staging area is clean" do
      before do
        git("commit", "--allow-empty", "--quiet", "-m", "Initial commit")
      end

      it "commits the version file with the correct message" do
        version_tag.create
        expect(git_output("log", "-1", "--pretty=%B")).to eq("Bump version to #{version_value}")
      end

      it "includes the version file in the commit" do
        version_tag.create
        expect(git_output("diff-tree", "--no-commit-id", "--name-only", "-r", "HEAD")).to include(version_path.to_s)
      end
    end

    context "when git tracks the Gemfile.lock it was given" do
      subject(:version_tag) { described_class.new(version, lockfile: Pathname("Gemfile.lock")) }

      before do
        File.write("Gemfile.lock", "PATH\n  specs:\n    my_gem (0.9.0)\n")
        git("add", "Gemfile.lock")
        git("commit", "--quiet", "-m", "Initial commit")
        File.write("Gemfile.lock", "PATH\n  specs:\n    my_gem (#{version_value})\n")
      end

      it "commits it with the version file" do
        version_tag.create
        expect(git_output("diff-tree", "--no-commit-id", "--name-only", "-r", "HEAD").split)
          .to contain_exactly(version_path.to_s, "Gemfile.lock")
      end
    end

    context "when the Gemfile.lock it was given is ignored" do
      subject(:version_tag) { described_class.new(version, lockfile: Pathname("Gemfile.lock")) }

      before do
        File.write(".gitignore", "Gemfile.lock\n")
        git("add", ".gitignore")
        git("commit", "--quiet", "-m", "Initial commit")
        File.write("Gemfile.lock", "PATH\n  specs:\n    my_gem (#{version_value})\n")
      end

      it "commits only the version file" do
        version_tag.create
        expect(git_output("diff-tree", "--no-commit-id", "--name-only", "-r", "HEAD").split)
          .to contain_exactly(version_path.to_s)
      end
    end

    context "when staging area has staged changes" do
      before do
        File.write("other.txt", "data")
        git("add", "other.txt")
      end

      it "raises an error" do
        expect { version_tag.create }.to raise_error(RuntimeError, DIRTY_STAGING_ERROR)
      end
    end
  end

  describe "#tag" do
    before { version_tag.create }

    it "creates a git tag matching the version tag" do
      version_tag.tag
      expect(git_output("tag").split("\n")).to include("v#{version_value}")
    end
  end

  describe "#untag" do
    before do
      version_tag.create
      version_tag.tag
    end

    it "removes the version tag" do
      version_tag.untag
      expect(git_output("tag").split("\n")).not_to include("v#{version_value}")
    end
  end

  describe "#reset" do
    before do
      git("add", "lib/my_gem/version.rb")
      git("commit", "--quiet", "-m", "Initial commit")
      File.write(version_path.to_s, "module MyGem\n  VERSION = \"2.0.0\".freeze\nend\n")
      version_tag.create
    end

    it "removes the last commit" do
      version_tag.reset
      expect(git_output("log", "--oneline").lines.count).to eq(1)
    end
  end

  describe "#reset with a tracked Gemfile.lock" do
    subject(:version_tag) { described_class.new(version, lockfile: Pathname("Gemfile.lock")) }

    let(:old_lock) { "PATH\n  specs:\n    my_gem (1.0.0)\n" }

    before do
      File.write("Gemfile.lock", old_lock)
      git("add", ".")
      git("commit", "--quiet", "-m", "Initial commit")
      File.write(version_path.to_s, "module MyGem\n  VERSION = \"2.0.0\".freeze\nend\n")
      File.write("Gemfile.lock", "PATH\n  specs:\n    my_gem (2.0.0)\n")
      version_tag.create
    end

    it "restores it with the version file" do
      version_tag.reset
      expect(File.read("Gemfile.lock")).to eq(old_lock)
    end
  end

  describe "#revert" do
    before do
      git("add", "lib/my_gem/version.rb")
      git("commit", "--quiet", "-m", "Initial commit")
      File.write(version_path.to_s, "module MyGem\n  VERSION = \"2.0.0\".freeze\nend\n")
      version_tag.create
    end

    it "creates a revert commit" do
      version_tag.revert
      expect(git_output("log", "-1", "--pretty=%B")).to start_with("Revert")
    end
  end

  describe "#tag when last commit is not a version bump" do
    before do
      File.write("README.md", "init")
      git("add", "README.md")
      git("commit", "--quiet", "-m", "Not a version bump")
    end

    it "raises an error" do
      expect { version_tag.tag }.to raise_error(RuntimeError, NOT_A_BUMP_ERROR)
    end
  end
end
