require "spec_helper"

RSpec.describe Gempilot::Rubygems::Env do
  let(:exclude_control) { "ruby2_keywords" }
  let(:include_control) { "erb" }

  describe "loaded gems" do
    it "ensures this project contains the include control" do
      expect(Gem.loaded_specs).to include(include_control)
    end

    it "ensures this project does not contain the exclude control" do
      expect(Gem.loaded_specs).not_to include(exclude_control)
    end
  end

  describe "#all_default_gems" do
    let(:all_default_gem_names) do
      subject.all_default_gems.map(&:name)
    end

    it "includes a gem this project does use" do
      expect(all_default_gem_names).to include include_control
    end

    it "includes a gem this project does not use" do
      expect(all_default_gem_names).to include exclude_control
    end
  end

  describe "#default_gems" do
    let(:default_gem_names) do
      subject.default_gems.map(&:name)
    end

    it "includes a gem this project does use" do
      expect(default_gem_names).to include include_control
    end

    it "does not include a gem this project does not use" do
      expect(default_gem_names).not_to include exclude_control
    end
  end

  describe "#default_gems for another bundle's lockfile" do
    subject(:env) { described_class.new(lockfile: root / "Gemfile.lock") }

    let(:root) { Pathname(Dir.mktmpdir("env_spec")) }
    let(:default_gem_names) { env.default_gems.map(&:name) }

    before do
      (root / "Gemfile").write(%(source "https://rubygems.org"\ngem "rbs"\n))
      Gempilot::Shell.run("bundle", "lock", "--local", chdir: root, unbundled: true)
    end

    after { FileUtils.rm_r(root) }

    it "includes a default gem that lockfile locks" do
      expect(default_gem_names).to include("tsort")
    end

    it "leaves out a default gem only the running bundle locks" do
      expect(default_gem_names).not_to include("erb")
    end

    it "lists a gem locked for several platforms once" do
      expect(default_gem_names.count("prism")).to eq(1)
    end
  end
end
