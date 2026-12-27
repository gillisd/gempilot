require "spec_helper"

RSpec.describe Gempilot::CLI::GemScaffold do
  include FileHelpers
  include ScaffoldHelpers

  describe "generated gemspec" do
    context "with a single-word gem" do
      let(:gemspec) { read("test_gem/test_gem.gemspec") }

      before { scaffold("test_gem") }

      it "fills in the gem's metadata", :aggregate_failures do
        expect(gemspec).to include('spec.name = "test_gem"', "TestGem::VERSION")
        expect(gemspec).to include('"Test Author"', '"test@example.com"', '"A test gem"')
        expect(gemspec).not_to include("TODO")
      end

      it "lists files with git ls-files" do
        expect(gemspec).to include("git", "ls-files", "IO.popen")
      end

      it "falls back to a glob when git lists no files" do
        expect(gemspec).to include("Dir.glob", "files.empty?")
      end
    end

    context "with a hyphenated gem" do
      let(:gemspec) { read("gempilot-encryption/gempilot-encryption.gemspec") }

      before { scaffold("gempilot-encryption") }

      it "requires the version file by its nested path" do
        expect(gemspec).to include('require_relative "lib/gempilot/encryption/version"')
      end

      it "reads the version from the nested module" do
        expect(gemspec).to include("Gempilot::Encryption::VERSION")
      end
    end
  end
end
