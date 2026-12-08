require "spec_helper"
require "stringio"

RSpec::Matchers.define_negated_matcher :exclude, :include

RSpec.describe Gempilot::CLI::GemScaffold do
  subject(:command) { described_class.new(stdout: StringIO.new) }

  def scaffold(name, *options)
    command.main(["--author", "Test Author", "--email", "test@example.com",
                  "--summary", "A test gem", "--ruby-version", "3.4.8",
                  "--test", "minitest", "--no-exe", "--no-git", *options, name])
  end

  describe "entry point loading" do
    context "with a single-word gem" do
      before { scaffold("test_gem", "--exe") }

      it "requires the entry point from test_helper" do
        expect(File.read("test_gem/test/test_helper.rb"))
          .to include('require "test_gem"').and(exclude("require_relative"))
      end

      it "requires the entry point from bin/console" do
        expect(File.read("test_gem/bin/console")).to include('require "test_gem"')
      end

      it "requires the entry point from the executable" do
        expect(File.read("test_gem/exe/test_gem")).to include('require "test_gem"')
      end
    end

    context "with an rspec gem" do
      before { scaffold("test_gem", "--test", "rspec") }

      it "requires the entry point from spec_helper" do
        expect(File.read("test_gem/spec/spec_helper.rb"))
          .to include('require "test_gem"').and(exclude("require_relative"))
      end
    end

    context "with a hyphenated gem" do
      before { scaffold("gempilot-encryption") }

      it "requires the real entry point from the shim" do
        expect(File.read("gempilot-encryption/lib/gempilot-encryption.rb"))
          .to include('require "gempilot/encryption"').and(exclude("require_relative"))
      end
    end
  end

  describe "helper loading" do
    context "with a minitest gem" do
      before { scaffold("test_gem") }

      it "requires test_helper relatively from the gem test" do
        expect(File.read("test_gem/test/test_gem_test.rb")).to include('require_relative "test_helper"')
      end

      it "requires test_helper relatively from the zeitwerk test" do
        expect(File.read("test_gem/test/zeitwerk_test.rb")).to include('require_relative "test_helper"')
      end
    end

    context "with an rspec gem" do
      before { scaffold("test_gem", "--test", "rspec") }

      it "requires spec_helper relatively from the gem spec" do
        expect(File.read("test_gem/spec/test_gem_spec.rb")).to include('require_relative "spec_helper"')
      end

      it "requires spec_helper relatively from the zeitwerk spec" do
        expect(File.read("test_gem/spec/zeitwerk_spec.rb")).to include('require_relative "spec_helper"')
      end
    end

    context "with a hyphenated rspec gem" do
      before { scaffold("gempilot-encryption", "--test", "rspec") }

      it "places the gem spec at the require path" do
        expect(File).not_to exist("gempilot-encryption/spec/gempilot_encryption_spec.rb")
      end

      it "requires spec_helper relatively from the nested gem spec" do
        expect(File.read("gempilot-encryption/spec/gempilot/encryption_spec.rb"))
          .to include('require_relative "../spec_helper"')
      end
    end
  end
end
