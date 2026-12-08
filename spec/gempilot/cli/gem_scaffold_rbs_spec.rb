require "spec_helper"
require "stringio"

RSpec.describe Gempilot::CLI::GemScaffold do
  include FileHelpers
  include ScaffoldHelpers

  subject(:command) { described_class.new(stdout: StringIO.new) }

  before { scaffold("test_gem") }

  describe "generated Rakefile rbs wiring" do
    let(:rakefile) { read("test_gem/Rakefile") }

    it "requires the gempilot rbs task library" do
      expect(rakefile).to include('require "gempilot/rbs_task"')
    end

    it "instantiates the rbs task" do
      expect(rakefile).to include("Gempilot::RBSTask.new")
    end

    it "validates rbs in the default task" do
      expect(rakefile).to include('task default: [:test, :rubocop, "rbs:validate"]')
    end
  end

  describe "generated CI workflow" do
    it "validates rbs" do
      expect(read("test_gem/.github/workflows/ci.yml")).to include("bundle exec rake rbs:validate")
    end
  end

  describe "generated Gemfile" do
    it "bundles rbs" do
      expect(read("test_gem/Gemfile")).to match(/^gem "rbs"$/)
    end
  end

  describe "generated .gitignore" do
    it "ignores the installed rbs collection" do
      expect(read("test_gem/.gitignore").lines(chomp: true)).to include("/.gem_rbs_collection/")
    end
  end

  describe "generated bin/setup" do
    it "runs rake setup after installing the bundle" do
      lines = read("test_gem/bin/setup").lines(chomp: true)
      expect(lines.last(2)).to eq(["bundle install", "bundle exec rake setup"])
    end
  end
end
