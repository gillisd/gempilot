require "spec_helper"

RSpec.describe "gempilot.gemspec" do
  include GemspecFiles
  include FileUtils

  let(:allowed) { %r{\A(?:(?:lib|exe|sig|data)/|README\.md\z|LICENSE\.txt\z)} }

  context "when built from this git checkout" do
    let(:files) { gemspec_files(InstalledGempilot::ROOT.join("gempilot.gemspec").to_s) }

    it "ships only runtime files" do
      expect(files.grep_v(allowed)).to eq([])
    end

    it "ships the executable, the templates and the signatures" do
      expect(files).to include("exe/gempilot", "data/templates/new/command.rb.erb",
                               "data/templates/gem/gemspec.erb", "sig/manifest.yaml", "lib/gempilot.rb")
    end

    it "leaves out development files" do
      expect(files).not_to include("CLAUDE.md", "issues.rec", "Rakefile", "rbs_collection.yaml", ".rubocop.yml")
    end
  end

  context "without a git repository" do
    let(:files) { gemspec_files("gempilot.gemspec") }
    let(:runtime_files) do
      %w[LICENSE.txt README.md data/templates/new/command.rb.erb exe/gempilot
         lib/gempilot.rb lib/gempilot/version.rb sig/manifest.yaml]
    end

    around do |example|
      Dir.mktmpdir("gemspec_spec") { |dir| Dir.chdir(dir) { example.run } }
    end

    before do
      mkdir_p("lib/gempilot")
      cp(InstalledGempilot::ROOT.join("gempilot.gemspec"), ".")
      cp(InstalledGempilot::ROOT.join("lib/gempilot/version.rb"), "lib/gempilot")
      %w[
        lib/gempilot.rb exe/gempilot sig/manifest.yaml data/templates/new/.keep data/templates/new/command.rb.erb
        README.md LICENSE.txt Rakefile CLAUDE.md docs/plan.md .claude/memory/x.md
      ].each do |path|
        mkdir_p(File.dirname(path))
        touch(path)
      end
    end

    it "globs only the allowlisted files" do
      expect(files).to eq(runtime_files)
    end

    it "globs its own files when loaded from another directory" do
      mkdir_p("elsewhere/lib")
      touch("elsewhere/lib/decoy.rb")
      expect(gemspec_files("gempilot.gemspec", from: "elsewhere")).to eq(runtime_files)
    end

    it "leaves out a listed file that is missing" do
      rm("LICENSE.txt")
      expect(files).to eq(runtime_files - ["LICENSE.txt"])
    end
  end
end
