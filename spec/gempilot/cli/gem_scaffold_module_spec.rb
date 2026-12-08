require "spec_helper"
require "stringio"

RSpec.describe Gempilot::CLI::GemScaffold do
  include FileHelpers
  include ScaffoldHelpers

  subject(:command) { described_class.new(stdout: StringIO.new) }

  describe "--module" do
    context "when the module is an acronym the gem name doesn't camelize to" do
      before { scaffold("html_utils", "--module", "HTMLUtils") }

      it "names the entry file's module as given" do
        expect(read("html_utils/lib/html_utils.rb")).to include("module HTMLUtils\n")
      end

      it "names the version file's module as given" do
        expect(read("html_utils/lib/html_utils/version.rb")).to include("module HTMLUtils\n")
      end

      it "teaches the loader the inflection" do
        expect(read("html_utils/lib/html_utils.rb"))
          .to include('loader.inflector.inflect("html_utils" => "HTMLUtils")')
      end

      it "sets the loader up after inflecting" do
        expect(read("html_utils/lib/html_utils.rb")).to include("    loader.setup\n  end\n")
      end

      it "uses the module in the gemspec" do
        expect(read("html_utils/html_utils.gemspec")).to include("spec.version = HTMLUtils::VERSION")
      end
    end

    context "when the module is what the gem name camelizes to" do
      before { scaffold("test_gem", "--module", "TestGem") }

      it "adds no inflection" do
        expect(read("test_gem/lib/test_gem.rb")).to include("LOADER = Zeitwerk::Loader.for_gem.tap(&:setup)")
      end
    end

    context "when the gem is an extension of an acronym gem" do
      before { scaffold("html_utils-parser", "--module", "HTMLUtils::Parser") }

      it "extends the base module as given" do
        expect(read("html_utils-parser/lib/html_utils/parser.rb")).to include("for_gem_extension(HTMLUtils)")
      end

      it "adds no inflection for the base gem's directory, which is the loader's root" do
        expect(read("html_utils-parser/lib/html_utils/parser.rb"))
          .to include("LOADER = Zeitwerk::Loader.for_gem_extension(HTMLUtils).tap(&:setup)")
      end
    end

    context "when an extension's own module is an acronym" do
      before { scaffold("html_utils-xml", "--module", "HTMLUtils::XML") }

      it "inflects the extension's file name only" do
        expect(read("html_utils-xml/lib/html_utils/xml.rb"))
          .to include('loader.inflector.inflect("xml" => "XML")')
      end
    end

    context "when the gem extends a namespace two levels deep (a-b-c)" do
      before { scaffold("a-b-c", "--module", "A::B::C") }

      it "extends the namespace it sits in, so the gem's own loader names its module" do
        expect(Gempilot::Project.new("a-b-c").module_name).to eq("A::B::C")
      end
    end

    context "when the module has a different number of segments than the gem name" do
      it "exits with an error" do
        expect(scaffold("html_utils", "--module", "HTML::Utils")).to eq(1)
      end
    end

    context "when the module is not a constant path" do
      it "exits with an error" do
        expect(scaffold("html_utils", "--module", "html_utils")).to eq(1)
      end
    end
  end
end
