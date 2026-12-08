require "spec_helper"

# Runs the real rbs CLI inside a minimal gem whose only dependency is rbs.
RSpec.describe Gempilot::RBSTask do
  include FileHelpers

  let(:rbs_task) { described_class.new(root: Pathname.pwd) }
  let(:collection) { Pathname("rbs_collection.yaml") }
  let(:lockfile) { Pathname("rbs_collection.lock.yaml") }
  let(:installed_collection) { Pathname(".gem_rbs_collection") }

  around do |example|
    old_app = Rake.application
    begin
      Rake.application = Rake::Application.new
      Dir.mktmpdir("rbs_task_spec") do |tmpdir|
        Dir.chdir(tmpdir) { Bundler.with_unbundled_env { example.run } }
      end
    ensure
      Rake.application = old_app
    end
  end

  def write_gem
    Pathname("Gemfile").write(%(source "https://rubygems.org"\ngem "rbs"\n))
    Gempilot::Shell.run("bundle", "lock", "--local")
    Pathname("lib").mkpath
    Pathname("lib/my_gem.rb").write(%(require "json"\n))
  end

  def write_sig(source)
    Pathname("sig").mkpath
    Pathname("sig/my_gem.rbs").write(source)
  end

  def gem_names(file)
    YAML.load_file(file).fetch("gems", []).map { it.fetch("name") }
  end

  def invoke(name)
    Rake::Task[name].invoke
  end

  before do
    write_gem
    rbs_task
  end

  context "when a Rakefile requires only gempilot/rbs_task" do
    it "loads gempilot" do
      script = 'require "rake"; require "gempilot/rbs_task"; print Gempilot::Shell'
      root = InstalledGempilot::ROOT
      result = Gempilot::Shell.capture(RbConfig.ruby, "-rbundler/setup", "-I#{root}/lib", "-e", script,
                                       env: { "BUNDLE_GEMFILE" => "#{root}/Gemfile" })
      expect(result.output).to eq("Gempilot::Shell")
    end
  end

  describe "task definitions" do
    %w[
      rbs:setup rbs:clobber rbs:validate rbs:default_gems
      rbs:collection:init rbs:collection:install rbs:collection:update
    ].each do |name|
      it "defines #{name}" do
        expect(Rake::Task).to be_task_defined(name)
      end
    end
  end

  describe "setup" do
    it "installs the collection" do
      invoke("setup")
      expect(installed_collection).to be_directory
    end

    context "when setup is already described" do
      let(:rbs_task) do
        Rake::Task.define_task(:setup).add_description("Prepare everything")
        described_class.new(root: Pathname.pwd)
      end

      it "keeps the existing description" do
        expect(Rake::Task["setup"].comment).to eq("Prepare everything")
      end
    end
  end

  describe "clobber" do
    it "removes the installed collection" do
      invoke("rbs:setup")
      invoke("clobber")
      expect(installed_collection).not_to exist
    end
  end

  describe "rbs:setup" do
    it "installs the collection" do
      invoke("rbs:setup")
      expect(installed_collection).to be_directory
    end

    it "pins the collection" do
      invoke("rbs:setup")
      expect(lockfile).to be_file
    end

    it "lists the stdlib the gem requires in the collection" do
      invoke("rbs:setup")
      expect(gem_names(collection)).to include("json")
    end

    it "pins the stdlib the gem requires" do
      invoke("rbs:setup")
      expect(gem_names(lockfile)).to include("json")
    end
  end

  describe "rbs:clobber" do
    it "removes the installed collection" do
      invoke("rbs:setup")
      invoke("rbs:clobber")
      expect(installed_collection).not_to exist
    end
  end

  describe "rbs:collection:init" do
    it "writes rbs_collection.yaml when it is missing" do
      invoke("rbs:collection:init")
      expect(collection).to be_file
    end

    it "leaves an existing rbs_collection.yaml alone" do
      collection.write("path: .gem_rbs_collection\n")
      invoke("rbs:collection:init")
      expect(read(collection)).to eq("path: .gem_rbs_collection\n")
    end
  end

  context "when the gem sits inside another project's git repository" do
    let(:rbs_task) { described_class.new(root: Pathname("nested_gem").expand_path) }

    before do
      Gempilot::Shell.run("git", "init", "--quiet", ".")
      collection.write("path: .gem_rbs_collection\n")
      Pathname("nested_gem").mkpath
      Dir.chdir("nested_gem") { write_gem }
    end

    it "writes the gem's own rbs_collection.yaml" do
      invoke("rbs:collection:init")
      expect(Pathname("nested_gem/rbs_collection.yaml")).to be_file
    end

    it "installs the gem's own collection" do
      invoke("rbs:setup")
      expect(Pathname("nested_gem/.gem_rbs_collection")).to be_directory
    end

    context "when the outer project requires other stdlib" do
      before { Pathname("lib/outer.rb").write(%(require "erb"\n)) }

      it "lists only the stdlib the gem requires" do
        invoke("rbs:default_gems")
        expect(gem_names(Pathname("nested_gem/rbs_collection.yaml"))).not_to include("erb")
      end
    end
  end

  describe "rbs:collection:install" do
    it "installs the collection" do
      invoke("rbs:collection:install")
      expect(installed_collection).to be_directory
    end
  end

  describe "rbs:collection:update" do
    before do
      invoke("rbs:collection:init")
      lockfile.delete if lockfile.exist?
    end

    it "writes the lockfile" do
      invoke("rbs:collection:update")
      expect(lockfile).to be_file
    end
  end

  describe "rbs:default_gems" do
    before { collection.write("path: .gem_rbs_collection\n") }

    it "adds a default gem the gem requires" do
      invoke("rbs:default_gems")
      expect(gem_names(collection)).to include("json")
    end

    it "leaves out a default gem the bundle locks but the gem does not require" do
      invoke("rbs:default_gems")
      expect(gem_names(collection)).not_to include("tsort")
    end

    it "adds only that one default gem" do
      expect { invoke("rbs:default_gems") }.to change { gem_names(collection).size }.by(1)
    end

    it "leaves out a default gem the gem does not use" do
      invoke("rbs:default_gems")
      expect(gem_names(collection)).not_to include("ruby2_keywords")
    end

    it "keeps the collection's other settings" do
      invoke("rbs:default_gems")
      expect(YAML.load_file(collection)).to include("path" => ".gem_rbs_collection")
    end

    context "when the collection already lists gems" do
      before do
        collection.write(<<~YAML)
          path: .gem_rbs_collection
          gems:
            - name: json
            - name: erb
            - name: tsort
              ignore: true
            - name: steep
        YAML
      end

      it "keeps an entry for a gem that does not ship with Ruby" do
        invoke("rbs:default_gems")
        expect(gem_names(collection)).to include("steep")
      end

      it "removes a default gem the gem no longer requires" do
        invoke("rbs:default_gems")
        expect(gem_names(collection)).not_to include("erb")
      end

      it "keeps a default gem entry that carries its own settings" do
        invoke("rbs:default_gems")
        expect(YAML.load_file(collection)["gems"]).to include({ "name" => "tsort", "ignore" => true })
      end

      it "does not list a gem twice" do
        invoke("rbs:default_gems")
        expect(gem_names(collection).count("json")).to eq(1)
      end
    end
  end

  describe "rbs:validate" do
    it "passes for signatures that resolve" do
      write_sig("module MyGem\n  def self.name: () -> String\nend\n")
      expect { invoke("rbs:validate") }.not_to raise_error
    end

    it "fails for a signature naming an unknown type" do
      write_sig("module MyGem\n  def self.name: () -> NoSuchType\nend\n")
      command = "bundle exec rbs --collection #{rbs_task.collection_yaml} -I sig validate"
      expect { invoke("rbs:validate") }
        .to raise_error(Gempilot::Shell::CommandFailed, "Command failed with status (1): [#{command}]")
    end
  end
end
