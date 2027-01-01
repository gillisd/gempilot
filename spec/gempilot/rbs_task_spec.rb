require "spec_helper"

# Runs the real rbs CLI inside a minimal gem whose only dependency is rbs.
RSpec.describe Gempilot::RBSTask do
  include FileHelpers

  subject(:rbs_task) { described_class.new(root: Pathname.pwd) }

  let(:collection) { Pathname("rbs_collection.yaml") }
  let(:lockfile) { Pathname("rbs_collection.lock.yaml") }
  let(:installed_collection) { Pathname(".gem_rbs_collection") }

  around do |example|
    old_app = Rake.application
    begin
      Rake.application = Rake::Application.new
      Dir.mktmpdir("rbs_task_spec") do |tmpdir|
        Dir.chdir(tmpdir) do
          Bundler.with_unbundled_env do
            ENV.update(SpecEnv::VARS)
            example.run
          end
        end
      end
    ensure
      Rake.application = old_app
    end
  end

  def write_gem
    Pathname("Gemfile").write(%(source "https://rubygems.org"\ngem "rbs"\n))
    Gempilot::Shell.run("bundle", "lock", "--local")
    Pathname("lib").mkpath
    Pathname("lib/my_gem.rb").write(%(require "socket"\n))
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
      rbs:setup rbs:clobber rbs:validate rbs:stdlib rbs:stdlib:prune
      rbs:collection:init rbs:collection:install rbs:collection:update
    ].each do |name|
      it "defines #{name}" do
        expect(Rake::Task).to be_task_defined(name)
      end
    end

    it "no longer defines rbs:default_gems" do
      expect(Rake::Task).not_to be_task_defined("rbs:default_gems")
    end
  end

  describe "setup" do
    it "installs the collection" do
      invoke("setup")
      expect(installed_collection).to be_directory
    end

    context "when setup is already described" do
      subject(:rbs_task) do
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

    context "when the gem requires a hyphenated library" do
      before { Pathname("lib/my_gem.rb").write(%(require "socket"\nrequire "io/console"\n)) }

      it "lists the stdlib the gem requires in the collection" do
        invoke("rbs:setup")
        expect(gem_names(collection)).to include("socket", "io-console")
      end

      it "pins the stdlib the gem requires" do
        invoke("rbs:setup")
        expect(gem_names(lockfile)).to include("socket", "io-console")
      end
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
    subject(:rbs_task) { described_class.new(root: Pathname("nested_gem").expand_path) }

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
      before { Pathname("lib/outer.rb").write(%(require "objspace"\n)) }

      it "lists the stdlib the gem requires" do
        invoke("rbs:stdlib")
        expect(gem_names(Pathname("nested_gem/rbs_collection.yaml"))).to include("socket")
      end

      it "leaves out the stdlib only the outer project requires" do
        invoke("rbs:stdlib")
        expect(gem_names(Pathname("nested_gem/rbs_collection.yaml"))).not_to include("objspace")
      end
    end
  end

  describe "rbs:collection:install" do
    it "installs the collection" do
      invoke("rbs:collection:install")
      expect(installed_collection).to be_directory
    end

    context "when the lock pins an rbs the bundle no longer has" do
      before do
        invoke("rbs:collection:install")
        Rake::Task["rbs:collection:install"].reenable
        locked = YAML.load_file(lockfile)
        locked["gems"].find { it["name"] == "rbs" }["version"] = "0.0.1"
        lockfile.write(YAML.dump(locked))
      end

      it "stops, naming the stale pin" do
        stale_pin = a_string_including("pins rbs 0.0.1, but the bundle has ")
        expect { invoke("rbs:collection:install") }.to raise_error(Gempilot::RBSCollection::Lock::Stale, stale_pin)
      end

      it "leaves the lock as it was", :aggregate_failures do
        expect { invoke("rbs:collection:install") }.to raise_error(Gempilot::RBSCollection::Lock::Stale)
        expect(YAML.load_file(lockfile)["gems"].find { it["name"] == "rbs" }["version"]).to eq("0.0.1")
      end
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

  describe "rbs:stdlib" do
    before { collection.write("path: .gem_rbs_collection\n") }

    it "adds stdlib the gem requires" do
      invoke("rbs:stdlib")
      expect(gem_names(collection)).to include("socket")
    end

    it "leaves out stdlib the bundle locks but the gem does not require" do
      invoke("rbs:stdlib")
      expect(gem_names(collection)).not_to include("tsort")
    end

    it "leaves out a default gem the gem does not use" do
      invoke("rbs:stdlib")
      expect(gem_names(collection)).not_to include("ruby2_keywords")
    end

    it "keeps the collection's other settings" do
      invoke("rbs:stdlib")
      expect(YAML.load_file(collection)).to include("path" => ".gem_rbs_collection")
    end

    context "when rbs_collection.yaml is missing" do
      before { collection.delete }

      it "keeps the sources rbs collection init writes" do
        invoke("rbs:stdlib")
        expect(YAML.load_file(collection)["sources"]).to include(a_hash_including("name" => "ruby/gem_rbs_collection"))
      end

      it "lists only the stdlib the gem requires" do
        invoke("rbs:stdlib")
        expect(gem_names(collection)).to eq(["socket"])
      end

      it "adds only that one library" do
        invoke("rbs:collection:init")
        expect { invoke("rbs:stdlib") }.to change { gem_names(collection).size }.by(1)
      end

      it "says what it added" do
        invoke("rbs:collection:init")
        expect { invoke("rbs:stdlib") }.to output("Added socket to rbs_collection.yaml\n").to_stdout
      end

      it "keeps every setting init wrote" do
        invoke("rbs:collection:init")
        expect { invoke("rbs:stdlib") }.not_to(change { YAML.load_file(collection).except("gems") })
      end
    end

    context "when the gem excludes a template that is not Ruby" do
      subject(:rbs_task) do
        described_class.new(root: Pathname.pwd, stdlib_exclude: ["lib/my_gem/templates/**/*.rb"])
      end

      before do
        Pathname("lib/my_gem/templates").mkpath
        Pathname("lib/my_gem/templates/migration.rb").write(%(<%= name %>\nrequire "monitor"\n))
      end

      it "lists only what the gem's Ruby requires" do
        invoke("rbs:stdlib")
        expect(gem_names(collection)).to eq(["socket"])
      end

      it "says an excluded file may still require what it removes" do
        collection.write("gems:\n  - name: monitor\n")
        expect { invoke("rbs:stdlib:prune") }.to output(
          "Added socket to rbs_collection.yaml\n" \
          "Removed monitor from rbs_collection.yaml: no Ruby file in lib/ or exe/ outside stdlib_exclude requires it\n",
        ).to_stdout
      end
    end

    context "when the gem excludes one glob given as a string" do
      subject(:rbs_task) do
        described_class.new(root: Pathname.pwd, stdlib_exclude: "lib/my_gem/templates/**/*.rb")
      end

      before do
        Pathname("lib/my_gem/templates").mkpath
        Pathname("lib/my_gem/templates/migration.rb").write(%(<%= name %>\nrequire "monitor"\n))
      end

      it "lists only what the gem's Ruby requires" do
        invoke("rbs:stdlib")
        expect(gem_names(collection)).to eq(["socket"])
      end
    end

    context "when the collection already lists what the gem requires" do
      before { collection.write("# Keep this comment\npath: .gem_rbs_collection\ngems:\n  - name: socket\n") }

      it "leaves the file untouched" do
        invoke("rbs:stdlib")
        expect(read(collection)).to eq("# Keep this comment\npath: .gem_rbs_collection\ngems:\n  - name: socket\n")
      end

      it "prints nothing" do
        expect { invoke("rbs:stdlib") }.not_to output.to_stdout
      end
    end

    context "when the gems list is not a list" do
      before { collection.write("gems: socket\n") }

      it "raises naming the file and the value" do
        expect { invoke("rbs:stdlib") }.to raise_error(
          Gempilot::RBSCollection::Invalid,
          %(#{rbs_task.collection_yaml}: "gems" must be a list of entries like "- name: json", got "socket"),
        )
      end
    end

    context "when the file is a list" do
      before { collection.write("- name: socket\n") }

      it "raises naming the file" do
        expect { invoke("rbs:stdlib") }.to raise_error(
          Gempilot::RBSCollection::Invalid,
          %(#{rbs_task.collection_yaml}: the file must be a map of settings, got [{"name" => "socket"}]),
        )
      end
    end

    context "when a gems entry is not a map" do
      before { collection.write("gems:\n  - socket\n") }

      it "raises naming the file and the entry" do
        expect { invoke("rbs:stdlib") }.to raise_error(
          Gempilot::RBSCollection::Invalid,
          %(#{rbs_task.collection_yaml}: each "gems" entry must be a map like "name: json", got "socket"),
        )
      end
    end

    context "when the collection lists a library rbs retired into a bundled gem" do
      before do
        collection.write("gems:\n  - name: socket\n  - name: logger\n")
        Pathname("lib/my_gem.rb").write(%(require "socket"\nrequire "logger"\n))
      end

      it "removes it" do
        invoke("rbs:stdlib")
        expect(gem_names(collection)).to eq(["socket"])
      end

      it "says rbs retired it" do
        expect { invoke("rbs:stdlib") }.to output(
          "Removed logger from rbs_collection.yaml: rbs no longer ships it as stdlib\n",
        ).to_stdout
      end
    end

    context "when the collection lists a library rbs names after more of the path" do
      before do
        collection.write("gems:\n  - name: cgi-escape\n")
        Pathname("lib/my_gem.rb").write(%(require "cgi/escape"\n))
      end

      it "keeps it and adds nothing" do
        invoke("rbs:stdlib")
        expect(gem_names(collection)).to eq(["cgi-escape"])
      end
    end

    it "leaves the file unchanged on a second run" do
      invoke("rbs:stdlib")
      first = read(collection)
      Rake::Task["rbs:stdlib"].reenable
      invoke("rbs:stdlib")
      expect(read(collection)).to eq(first)
    end

    context "when the gem requires hyphenated libraries" do
      before { Pathname("lib/my_gem.rb").write(%(require "io/console"\nrequire "net/http"\n)) }

      it "lists them by their library names" do
        invoke("rbs:stdlib")
        expect(gem_names(collection)).to include("io-console", "net-http")
      end

      it "does not list the first segment of their paths" do
        invoke("rbs:stdlib")
        expect(gem_names(collection)).not_to include("io", "net")
      end
    end

    context "when the gem requires stdlib that is not a default gem" do
      before { Pathname("lib/my_gem.rb").write(%(require "monitor"\n)) }

      it "lists it" do
        invoke("rbs:stdlib")
        expect(gem_names(collection)).to eq(["monitor"])
      end
    end

    context "when the collection's gems list is null" do
      before { collection.write("path: .gem_rbs_collection\ngems:\n") }

      it "lists the stdlib the gem requires" do
        invoke("rbs:stdlib")
        expect(YAML.load_file(collection)["gems"]).to eq([{ "name" => "socket" }])
      end
    end

    context "when the collection is empty" do
      before { collection.write("") }

      it "raises, saying how to get a fresh one" do
        expect { invoke("rbs:stdlib") }.to raise_error(
          Gempilot::RBSCollection::Invalid,
          "#{rbs_task.collection_yaml}: the file is empty: " \
          "restore it, or delete it so rbs collection init writes a fresh one, got nil",
        )
      end
    end

    context "when the required library's entry carries its own settings" do
      before { collection.write("gems:\n  - name: socket\n    ignore: true\n") }

      it "keeps the entry as it is, once" do
        invoke("rbs:stdlib")
        expect(YAML.load_file(collection)["gems"]).to eq([{ "name" => "socket", "ignore" => true }])
      end
    end

    context "when the collection lists the required library twice" do
      before { collection.write("gems:\n  - name: socket\n  - name: socket\n") }

      it "lists it once" do
        invoke("rbs:stdlib")
        expect(gem_names(collection)).to eq(["socket"])
      end

      it "says it removed the repeat" do
        expect { invoke("rbs:stdlib") }.to output(
          "Removed 1 repeated socket entry from rbs_collection.yaml\n",
        ).to_stdout
      end
    end

    context "when the bundle's rbs lacks what rbs:stdlib reads" do
      before do
        require "rbs"
        hide_const("RBS::Collection::Config::LockfileGenerator::ALUMNI_STDLIBS")
        collection.write("gems: []\n")
      end

      it "says it skipped the sync" do
        expect { invoke("rbs:stdlib") }.to output(
          "Skipped rbs:stdlib: rbs #{RBS::VERSION} has no " \
          "RBS::Collection::Config::LockfileGenerator::ALUMNI_STDLIBS, which rbs:stdlib reads to tell what is stdlib\n",
        ).to_stderr
      end

      it "leaves the file as it was" do
        expect { invoke("rbs:stdlib") }.to output.to_stderr.and(not_change { collection.read })
      end
    end

    context "when the collection lists stdlib the gem does not require" do
      before { collection.write("gems:\n  - name: socket\n  - name: objspace\n") }

      it "keeps the entry" do
        invoke("rbs:stdlib")
        expect(gem_names(collection)).to eq(%w[socket objspace])
      end

      it "prints nothing" do
        expect { invoke("rbs:stdlib") }.not_to output.to_stdout
      end
    end

    context "when the collection already lists gems" do
      before do
        collection.write(<<~YAML)
          path: .gem_rbs_collection
          gems:
            - name: socket
            - name: objspace
            - name: io-console
            - name: tsort
              ignore: true
            - name: steep
        YAML
        Pathname("lib/my_gem.rb").write(%(require "socket"\nrequire "io/console"\nrequire "monitor"\n))
      end

      it "keeps a hyphenated library the gem requires" do
        invoke("rbs:stdlib")
        expect(gem_names(collection)).to include("io-console")
      end

      it "keeps the entries' order and adds new libraries after them" do
        invoke("rbs:stdlib")
        expect(gem_names(collection)).to eq(%w[socket objspace io-console tsort steep monitor])
      end

      it "keeps an entry for a gem that is not stdlib" do
        invoke("rbs:stdlib")
        expect(gem_names(collection)).to include("steep")
      end

      it "keeps stdlib the gem no longer requires" do
        invoke("rbs:stdlib")
        expect(gem_names(collection)).to include("objspace")
      end

      it "says only what it added" do
        expect { invoke("rbs:stdlib") }.to output("Added monitor to rbs_collection.yaml\n").to_stdout
      end

      it "keeps a stdlib entry that carries its own settings" do
        invoke("rbs:stdlib")
        expect(YAML.load_file(collection)["gems"]).to include({ "name" => "tsort", "ignore" => true })
      end

      it "does not list a gem twice" do
        invoke("rbs:stdlib")
        expect(gem_names(collection).count("socket")).to eq(1)
      end
    end

    context "when pruning a collection that already lists gems" do
      before do
        collection.write("path: .gem_rbs_collection\ngems:\n  - name: socket\n  - name: objspace\n  - name: steep\n")
        Pathname("lib/my_gem.rb").write(%(require "socket"\nrequire "monitor"\n))
      end

      it "removes stdlib the gem no longer requires" do
        invoke("rbs:stdlib:prune")
        expect(gem_names(collection)).to eq(%w[socket steep monitor])
      end

      it "says what it added and removed and why" do
        expect { invoke("rbs:stdlib:prune") }.to output(
          "Added monitor to rbs_collection.yaml\n" \
          "Removed objspace from rbs_collection.yaml: no Ruby file in lib/ or exe/ requires it\n",
        ).to_stdout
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
