require "spec_helper"

RSpec.describe Gempilot::CLI::GemScaffold do
  include FileHelpers
  include ScaffoldHelpers

  describe "generated entry file" do
    context "with a single-word gem" do
      let(:entry) { read("test_gem/lib/test_gem.rb") }

      before { scaffold("test_gem") }

      it "sets up a Zeitwerk loader in the gem's module", :aggregate_failures do
        expect(entry).to include('require "zeitwerk"')
        expect(entry).to include("LOADER = Zeitwerk::Loader.for_gem.tap(&:setup)")
        expect(entry).to include("module TestGem")
        expect(entry).not_to include("LOADER.ignore")
      end

      it "uses for_gem rather than for_gem_extension", :aggregate_failures do
        expect(entry).to include("Zeitwerk::Loader.for_gem")
        expect(entry).not_to include("for_gem_extension")
      end
    end

    context "with a hyphenated gem" do
      before { scaffold("gempilot-encryption") }

      it "uses for_gem_extension on the parent namespace" do
        expect(read("gempilot-encryption/lib/gempilot/encryption.rb")).to include("for_gem_extension", "Gempilot")
      end

      it "sets up no loader in the hyphenated shim" do
        expect(read("gempilot-encryption/lib/gempilot-encryption.rb")).not_to include("zeitwerk")
      end
    end
  end

  describe "generated version file" do
    context "with a single-word gem" do
      let(:version_rb) { read("test_gem/lib/test_gem/version.rb") }

      before { scaffold("test_gem") }

      it "starts the gem's module at version 0.0.1" do
        expect(version_rb).to include("module TestGem", 'VERSION = "0.0.1"')
      end

      it "freezes VERSION" do
        expect(version_rb).to include(".freeze")
      end

      it "declares exactly one module", :aggregate_failures do
        expect(version_rb).to include("module TestGem", "VERSION")
        expect(version_rb.scan(/^ *module /).size).to eq(1)
      end
    end

    context "with a multi-word gem" do
      before { scaffold("my_cool_gem") }

      it "camelizes the module name" do
        expect(read("my_cool_gem/lib/my_cool_gem/version.rb")).to include("module MyCoolGem")
      end
    end

    context "with a hyphenated gem" do
      before { scaffold("gempilot-encryption") }

      it "nests VERSION in both modules" do
        expect(read("gempilot-encryption/lib/gempilot/encryption/version.rb"))
          .to include("module Gempilot", "module Encryption", "VERSION")
      end
    end
  end
end
