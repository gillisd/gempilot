require "spec_helper"

RSpec.describe Gempilot::CLI::GemScaffold do
  include FileHelpers
  include ScaffoldHelpers

  describe "generated Gemfile" do
    let(:gemfile) { read("test_gem/Gemfile") }
    let(:gem_names) { gemfile.scan(/^gem "([^"]+)"/).flatten }

    context "with a minitest gem" do
      before { scaffold("test_gem") }

      it "bundles gempilot but not warning", :aggregate_failures do
        expect(gemfile).to include('gem "gempilot"')
        expect(gemfile).not_to include('gem "warning"')
      end

      it "lists gems alphabetically" do
        expect(gem_names).to eq(gem_names.sort)
      end
    end

    context "with an rspec gem" do
      before { scaffold("test_gem", "--test", "rspec") }

      it "bundles rspec and gempilot but not minitest", :aggregate_failures do
        expect(gemfile).to include('gem "rspec"', 'gem "gempilot"')
        expect(gemfile).not_to include('gem "minitest"')
      end

      it "lists gems alphabetically" do
        expect(gem_names).to eq(gem_names.sort)
      end
    end
  end
end
