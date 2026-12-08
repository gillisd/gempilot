require "spec_helper"
require "stringio"

RSpec.describe Gempilot::CLI::GemScaffold do
  subject(:command) { described_class.new(stdout: StringIO.new) }

  def create(name, *options)
    command.main([
                   "--author", "Test Author", "--email", "test@example.com",
                   "--summary", "A test gem", "--ruby-version", "3.4.8",
                   "--test", "minitest", "--no-exe", "--no-git", *options, name
                 ])
  end

  describe "--module" do
    context "when the module is an acronym the gem name doesn't camelize to" do
      before { create("html_utils", "--module", "HTMLUtils") }

      it "names the entry file's module as given" do
        expect(File.read("html_utils/lib/html_utils.rb")).to include("module HTMLUtils\n")
      end

      it "names the version file's module as given" do
        expect(File.read("html_utils/lib/html_utils/version.rb")).to include("module HTMLUtils\n")
      end

      it "teaches the loader the inflection" do
        expect(File.read("html_utils/lib/html_utils.rb"))
          .to include('loader.inflector.inflect("html_utils" => "HTMLUtils")')
      end

      it "sets the loader up after inflecting" do
        expect(File.read("html_utils/lib/html_utils.rb")).to include("    loader.setup\n  end\n")
      end

      it "uses the module in the gemspec" do
        expect(File.read("html_utils/html_utils.gemspec")).to include("spec.version = HTMLUtils::VERSION")
      end
    end

    context "when the module is what the gem name camelizes to" do
      before { create("test_gem", "--module", "TestGem") }

      it "adds no inflection" do
        expect(File.read("test_gem/lib/test_gem.rb")).to include("LOADER = Zeitwerk::Loader.for_gem.tap(&:setup)")
      end
    end

    context "when the gem is an extension of an acronym gem" do
      before { create("html_utils-parser", "--module", "HTMLUtils::Parser") }

      it "extends the base module as given" do
        expect(File.read("html_utils-parser/lib/html_utils/parser.rb")).to include("for_gem_extension(HTMLUtils)")
      end

      it "inflects only the segment that needs it" do
        expect(File.read("html_utils-parser/lib/html_utils/parser.rb"))
          .to include('loader.inflector.inflect("html_utils" => "HTMLUtils")')
      end
    end

    context "when the module has a different number of segments than the gem name" do
      it "exits with an error" do
        expect(create("html_utils", "--module", "HTML::Utils")).to eq(1)
      end
    end

    context "when the module is not a constant path" do
      it "exits with an error" do
        expect(create("html_utils", "--module", "html_utils")).to eq(1)
      end
    end
  end
end
