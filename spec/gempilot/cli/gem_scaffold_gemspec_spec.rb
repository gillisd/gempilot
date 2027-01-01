require "spec_helper"
require "stringio"

RSpec.describe Gempilot::CLI::GemScaffold do
  include FileUtils
  include GemspecFiles

  let(:command) { described_class.new(stdout: StringIO.new) }
  let(:files) { gemspec_files("test_gem/test_gem.gemspec") }
  let(:runtime_files) { ["LICENSE.txt", "README.md", "lib/test_gem.rb", "lib/test_gem/version.rb"] }

  around do |example|
    Dir.mktmpdir("gem_scaffold_gemspec_spec") { |dir| Dir.chdir(dir) { example.run } }
  end

  before do
    command.main([
                   "--author", "Test Author", "--email", "test@example.com",
                   "--summary", "A test gem", "--ruby-version", "3.4.8",
                   "--test", "minitest", "--no-exe", "--no-git", "test_gem"
                 ])
    ["CLAUDE.md", "docs/plan.md", ".claude/memory/x.md", "issues.rec"].each { write_file("test_gem/#{it}") }
  end

  def write_file(path)
    mkdir_p(File.dirname(path))
    touch(path)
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

    it "declares no executables without exe/" do
      expect(gemspec_executables("test_gem/test_gem.gemspec")).to eq([])
    end
  end

  context "with the gem inside a larger git repository" do
    before do
      write_file("other/lib/other.rb")
      git("init", "--quiet", chdir: ".")
      git("add", "--all", chdir: ".")
    end

    it "lists paths relative to the gem" do
      expect(files).to eq(runtime_files)
    end
  end

  context "without a git repository" do
    it "globs only the allowlisted files" do
      expect(files).to eq(runtime_files)
    end
  end
end
