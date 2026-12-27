require "spec_helper"

RSpec.describe Gempilot::CLI::GemScaffold do
  include FileHelpers
  include ScaffoldHelpers

  describe "generated tooling" do
    let(:rubocop_yml) { read("test_gem/.rubocop.yml") }
    let(:rakefile) { read("test_gem/Rakefile") }
    let(:workflow) { read("test_gem/.github/workflows/ci.yml") }

    context "with a minitest gem" do
      before { scaffold("test_gem") }

      it "renders .rubocop.yml with the minitest plugin", :aggregate_failures do
        expect(rubocop_yml).not_to include("<%")
        expect(rubocop_yml).to include("rubocop-minitest")
      end

      it "leaves the nonexistent Style/RedundantLineBreak cop out of .rubocop.yml" do
        expect(rubocop_yml).not_to include("Style/RedundantLineBreak")
      end

      it "wires gempilot's version task into the Rakefile" do
        expect(rakefile).to include('require "gempilot/version_task"', "Gempilot::VersionTask.new")
      end

      it "creates the CI workflow" do
        expect(Pathname("test_gem/.github/workflows/ci.yml")).to exist
      end

      it "runs the tests and rubocop in CI" do
        expect(workflow).to include("bundle exec rake test", "bundle exec rake rubocop")
      end
    end

    context "with an rspec gem" do
      before { scaffold("test_gem", "--test", "rspec") }

      it "uses the rspec plugin instead of minitest's in .rubocop.yml", :aggregate_failures do
        expect(rubocop_yml).to include("rubocop-rspec")
        expect(rubocop_yml).not_to include("rubocop-minitest")
      end

      it "defines the spec task without minitest in the Rakefile", :aggregate_failures do
        expect(rakefile).to include("rspec/core/rake_task", ":spec")
        expect(rakefile).not_to include("minitest")
      end

      it "runs the specs instead of the test task in CI", :aggregate_failures do
        expect(workflow).to include("bundle exec rake spec")
        expect(workflow).not_to include("bundle exec rake test")
      end
    end

    context "with a hyphenated gem" do
      before { scaffold("gempilot-encryption") }

      it "wires gempilot's zeitwerk task into the Rakefile" do
        expect(read("gempilot-encryption/Rakefile")).to include("Gempilot::ZeitwerkTask.new")
      end
    end
  end
end
