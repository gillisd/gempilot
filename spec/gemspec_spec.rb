require "spec_helper"

RSpec.describe "gempilot.gemspec" do
  include GemspecFiles
  include FileUtils

  let(:allowed) { %r{\A(?:(?:lib|exe|sig|data)/|README\.md\z|LICENSE\.txt\z)} }

  def git(*args)
    Gempilot::Shell.run("git", *args)
  end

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

  context "with a copy in a new directory" do
    let(:files) { gemspec_files("gempilot.gemspec") }
    let(:runtime_files) do
      %w[LICENSE.txt README.md data/templates/new/.keep data/templates/new/command.rb.erb exe/gempilot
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
        data.txt signing_key.pem lib.rb examples/demo.rb
      ].each do |path|
        mkdir_p(File.dirname(path))
        touch(path)
      end
      mkdir_p("elsewhere/lib")
      touch("elsewhere/lib/decoy.rb")
    end

    context "without a git repository" do
      it "globs only the allowlisted files" do
        expect(files).to eq(runtime_files)
      end

      it "globs its own files when loaded from another directory" do
        expect(gemspec_files("gempilot.gemspec", from: "elsewhere")).to eq(runtime_files)
      end

      it "leaves out a listed file that is missing" do
        rm("LICENSE.txt")
        expect(files).to eq(runtime_files - ["LICENSE.txt"])
      end
    end

    context "with every file tracked" do
      before do
        git("init", "--quiet")
        git("add", "--all")
        touch("lib/untracked.rb")
      end

      it "ships only tracked runtime files" do
        expect(files).to eq(runtime_files)
      end

      it "ships the same files when loaded from another directory" do
        expect(gemspec_files("gempilot.gemspec", from: "elsewhere")).to eq(runtime_files)
      end

      it "lists a tracked file that is missing, so the build refuses it" do
        rm("lib/gempilot.rb")
        expect(files).to include("lib/gempilot.rb")
      end
    end

    context "with none of the runtime files tracked" do
      before do
        git("init", "--quiet")
        git("add", "Rakefile", "gempilot.gemspec")
      end

      it "ships nothing untracked" do
        expect(files).to eq([])
      end
    end
  end
end
