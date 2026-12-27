require "spec_helper"

RSpec.describe Gempilot::CLI::GemScaffold do
  include FileHelpers
  include ScaffoldHelpers

  describe "generated tests" do
    context "with a minitest gem" do
      before { scaffold("test_gem") }

      it "loads minitest and its reporters from test_helper" do
        expect(read("test_gem/test/test_helper.rb")).to include("minitest/autorun", "minitest/reporters")
      end

      it "tests the gem's version" do
        expect(read("test_gem/test/test_gem_test.rb"))
          .to include("class TestGemTest < Minitest::Test", "TestGem::VERSION")
      end

      it "eager loads the gem in the zeitwerk test" do
        expect(read("test_gem/test/zeitwerk_test.rb"))
          .to include("class ZeitwerkTest < Minitest::Test", "TestGem::LOADER.eager_load(force: true)")
      end
    end

    context "with an rspec gem" do
      before { scaffold("test_gem", "--test", "rspec") }

      it "configures RSpec without monkey patching in spec_helper" do
        expect(read("test_gem/spec/spec_helper.rb")).to include("RSpec.configure", "disable_monkey_patching!")
      end

      it "specs the gem's version" do
        expect(read("test_gem/spec/test_gem_spec.rb")).to include("RSpec.describe TestGem", "TestGem::VERSION")
      end

      it "eager loads the gem in the zeitwerk spec" do
        expect(read("test_gem/spec/zeitwerk_spec.rb"))
          .to include('RSpec.describe "Zeitwerk"', "TestGem::LOADER.eager_load(force: true)")
      end
    end

    context "with a hyphenated gem" do
      before { scaffold("gempilot-encryption") }

      it "names the nested module in the zeitwerk test" do
        expect(read("gempilot-encryption/test/zeitwerk_test.rb")).to include("Gempilot::Encryption::LOADER")
      end

      it "names the nested module in the gem test" do
        expect(read("gempilot-encryption/test/gempilot_encryption_test.rb"))
          .to include("Gempilot::Encryption::VERSION")
      end
    end
  end
end
