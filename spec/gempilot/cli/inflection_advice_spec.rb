require "spec_helper"

# Loads a real gem in a child Ruby and asks its Zeitwerk loader.
RSpec.describe Gempilot::CLI::InflectionAdvice, :tmpdir do
  include GemLayout

  subject(:advice) { described_class.new(constant, project) }

  let(:project) { Gempilot::Project.new(Dir.pwd) }
  let(:constant) { Gempilot::GemConstant.new(input:, gem_module: "MyGem", require_path: "my_gem") }
  let(:input) { "HTMLParser" }
  let(:loader_configuration) { "" }
  let(:entry_source) { zeitwerk_entry("MyGem", configuration: loader_configuration) }

  def could_not_ask = a_string_starting_with("Could not ask how Zeitwerk reads lib/my_gem/html_parser.rb")

  def html_parser_advice
    [
      "Zeitwerk expects lib/my_gem/html_parser.rb to define MyGem::HtmlParser, not MyGem::HTMLParser.",
      "Add to your loader:",
      '  loader.inflector.inflect("html_parser" => "HTMLParser")',
    ]
  end

  before do
    write_gem("my_gem", "MyGem", entry: entry_source)
    write_file(constant.lib_path)
  end

  describe "#lines" do
    it "names what the loader expects and the inflection that fixes it" do
      expect(advice.lines).to eq(html_parser_advice)
    end

    context "when the constant is what the loader expects" do
      let(:input) { "Services::TokenValidator" }

      it "is empty" do
        expect(advice.lines).to be_empty
      end
    end

    context "when the loader already has the inflection" do
      let(:loader_configuration) { inflect("html_parser" => "HTMLParser") }

      it "is empty" do
        expect(advice.lines).to be_empty
      end
    end

    context "when the loader has one of two inflections the constant needs" do
      let(:input) { "API::HTMLParser" }
      let(:loader_configuration) { inflect("api" => "API") }

      it "names only the missing one" do
        expect(advice.lines.last(2))
          .to eq(["Add to your loader:", '  loader.inflector.inflect("html_parser" => "HTMLParser")'])
      end
    end

    context "when the gem prints while it loads" do
      let(:input) { "Plain" }
      let(:loader_configuration) { 'puts "my_gem loaded"' }

      it "is not misled by that output" do
        expect(advice.lines).to be_empty
      end
    end

    context "when the gem prints an unterminated line while it loads" do
      let(:loader_configuration) { 'print "loading..."' }

      it "still reads the loader's answer" do
        expect(advice.lines.first).to include("to define MyGem::HtmlParser, not MyGem::HTMLParser")
      end
    end

    context "when the loader ignores the file" do
      let(:loader_configuration) { %(loader.ignore("\#{__dir__}/my_gem/html_parser.rb")) }

      it "is empty, because Zeitwerk never loads the file" do
        expect(advice.lines).to be_empty
      end
    end

    context "when the loader collapses the file's directory" do
      let(:input) { "Concerns::Thing" }
      let(:loader_configuration) { %(loader.collapse("\#{__dir__}/my_gem/concerns")) }

      it "names what the loader expects and offers no inflection, since the directory adds no namespace" do
        expect(advice.lines)
          .to eq(["Zeitwerk expects lib/my_gem/concerns/thing.rb to define MyGem::Thing, not MyGem::Concerns::Thing."])
      end
    end

    context "when the loader collapses the directory of a file that needs an inflection" do
      let(:input) { "API::HTMLThing" }
      let(:loader_configuration) { %(loader.collapse("\#{__dir__}/my_gem/api")) }

      it "offers the file's inflection and none for the collapsed directory" do
        expect(advice.lines.last(2))
          .to eq(["Add to your loader:", '  loader.inflector.inflect("html_thing" => "HTMLThing")'])
      end
    end

    context "when the loader collapses a directory below an ordinary one" do
      let(:input) { "Models::Concerns::HTMLThing" }
      let(:loader_configuration) { %(loader.collapse("\#{__dir__}/my_gem/*/concerns")) }

      it "pairs each remaining file name with its own constant" do
        expect(advice.lines.last(2))
          .to eq(["Add to your loader:", '  loader.inflector.inflect("html_thing" => "HTMLThing")'])
      end
    end

    context "when the gem has no Zeitwerk loader" do
      let(:entry_source) { loaderless_entry("MyGem") }

      it "says the loader could not be asked" do
        expect(advice.lines).to contain_exactly(could_not_ask)
      end
    end

    context "when the gem fails to load" do
      let(:entry_source) { GemLayout::BROKEN_ENTRY }

      it "says the loader could not be asked" do
        expect(advice.lines).to contain_exactly(could_not_ask)
      end

      it "keeps the gem's backtrace off the terminal" do
        expect { advice.lines }.not_to output.to_stderr_from_any_process
      end
    end

    context "when the gem has a lockfile whose bundle can't be loaded" do
      before { write_unloadable_bundle }

      it "says the loader could not be asked, because the gem is loaded inside its bundle" do
        expect(advice.lines).to contain_exactly(could_not_ask)
      end
    end
  end
end
