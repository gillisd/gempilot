require "spec_helper"
require "stringio"

RSpec.describe Gempilot::CLI::GemScaffold do
  include GemLayout
  include GemspecFiles

  let(:command) { described_class.new(stdout: StringIO.new) }
  let(:exe) { "--no-exe" }
  let(:files) { gemspec_files("test_gem/test_gem.gemspec") }
  let(:runtime_files) do
    ["LICENSE.txt", "README.md", "lib/test_gem.rb", "lib/test_gem/.settings.yml", "lib/test_gem/version.rb"]
  end
  let(:development_files) do
    ["CLAUDE.md", "docs/plan.md", ".claude/memory/x.md", "issues.rec",
     "signing_key.pem", "lib.rb", "libfoo/x.rb", "examples/demo.rb", "README.md.bak"]
  end

  before do
    command.main([
                   "--author", "Test Author", "--email", "test@example.com",
                   "--summary", "A test gem", "--ruby-version", "3.4.8",
                   "--test", "minitest", exe, "--no-git", "test_gem"
                 ])
    [*development_files, "lib/test_gem/.settings.yml"].each { write_file("test_gem/#{it}") }
  end

  def git(*args, chdir:)
    Gempilot::Shell.run("git", *args, chdir:)
  end

  context "with the gem in its own git repository" do
    before do
      git("init", "--quiet", chdir: "test_gem")
      git("add", "--all", chdir: "test_gem")
      write_file("test_gem/lib/test_gem/untracked.rb")
    end

    it "ships only tracked runtime files" do
      expect(files).to eq(runtime_files)
    end

    it "lists a tracked file that is missing, so the build refuses it" do
      File.delete("test_gem/lib/test_gem.rb")
      expect(files).to include("lib/test_gem.rb")
    end

    it "declares no executables without exe/" do
      expect(gemspec_executables("test_gem/test_gem.gemspec")).to eq([])
    end
  end

  context "with an executable" do
    let(:exe) { "--exe" }

    before do
      git("init", "--quiet", chdir: "test_gem")
      git("add", "--all", chdir: "test_gem")
    end

    it "ships the executable" do
      expect(files).to include("exe/test_gem")
    end

    it "declares the executable" do
      expect(gemspec_executables("test_gem/test_gem.gemspec")).to eq(["test_gem"])
    end
  end

  context "with a git repository that tracks none of the runtime files" do
    before do
      git("init", "--quiet", chdir: "test_gem")
      git("add", "CLAUDE.md", "test_gem.gemspec", chdir: "test_gem")
    end

    it "ships nothing untracked" do
      expect(files).to eq([])
    end
  end

  context "with the gem inside a larger git repository" do
    before do
      write_file("other/lib/other.rb")
      write_file("lib/decoy.rb")
      git("init", "--quiet", chdir: ".")
      git("add", "--all", chdir: ".")
      write_file("test_gem/lib/test_gem/untracked.rb")
    end

    it "lists paths relative to the gem" do
      expect(files).to eq(runtime_files)
    end

    it "lists the same paths when loaded from the repository root" do
      expect(gemspec_files("test_gem/test_gem.gemspec", from: ".")).to eq(runtime_files)
    end
  end

  describe "the pathname require" do
    def gemspec_source
      File.read("test_gem/test_gem.gemspec")
    end

    it "is written for a Ruby before 4.0, where Pathname is not core" do
      expect(gemspec_source).to start_with(%(require "pathname"\n))
    end

    context "with Ruby 4.0 or later" do
      before do
        FileUtils.rm_rf("test_gem")
        command.main([
                       "--author", "Test Author", "--email", "test@example.com",
                       "--summary", "A test gem", "--ruby-version", "4.0.0",
                       "--test", "minitest", "--no-exe", "--no-git", "test_gem"
                     ])
      end

      it "is left out" do
        expect(gemspec_source).not_to include(%(require "pathname"))
      end
    end
  end

  context "without a git repository" do
    it "globs only the allowlisted files" do
      expect(files).to eq(runtime_files)
    end

    it "globs the gem's own files when loaded from another directory" do
      write_file("lib/decoy.rb")
      expect(gemspec_files("test_gem/test_gem.gemspec", from: ".")).to eq(runtime_files)
    end

    it "leaves out a listed file that is missing" do
      File.delete("test_gem/LICENSE.txt")
      expect(files).to eq(runtime_files - ["LICENSE.txt"])
    end
  end
end
