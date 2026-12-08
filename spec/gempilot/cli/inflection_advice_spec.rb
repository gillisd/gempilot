require "spec_helper"

# Loads a real gem in a child Ruby and asks its Zeitwerk loader.
RSpec.describe Gempilot::CLI::InflectionAdvice, :tmpdir do
  include GemLayout

  subject(:advice) { described_class.new(constant, project) }

  let(:project) { Gempilot::Project.new(Dir.pwd) }
  let(:constant) { Gempilot::GemConstant.new(input:, gem_module: "MyGem", require_path: "my_gem") }
  let(:input) { "HTMLParser" }
  let(:loader_configuration) { "" }
  let(:entry_source) do
    <<~RUBY
      require "zeitwerk"
      module MyGem
        Zeitwerk::Loader.for_gem.tap do |loader|
          #{loader_configuration}
          loader.setup
        end
      end
    RUBY
  end

  def could_not_ask = a_string_starting_with("Could not ask my_gem's Zeitwerk loader")

  def html_parser_advice
    [
      "Zeitwerk expects lib/my_gem/html_parser.rb to define MyGem::HtmlParser, not MyGem::HTMLParser.",
      "Add to your loader:",
      '  loader.inflector.inflect("html_parser" => "HTMLParser")',
    ]
  end

  def write_generated_file
    Pathname(constant.lib_path).tap { it.dirname.mkpath }.write("")
  end

  before do
    write_gem("my_gem", "MyGem")
    Pathname("lib/my_gem.rb").write(entry_source)
    write_generated_file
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
      let(:loader_configuration) { 'loader.inflector.inflect("html_parser" => "HTMLParser")' }

      it "is empty" do
        expect(advice.lines).to be_empty
      end
    end

    context "when the loader has one of two inflections the constant needs" do
      let(:input) { "API::HTMLParser" }
      let(:loader_configuration) { 'loader.inflector.inflect("api" => "API")' }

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

      it "names what the loader expects, which no inflection can change" do
        expect(advice.lines)
          .to eq(["Zeitwerk expects lib/my_gem/concerns/thing.rb to define MyGem::Thing, not MyGem::Concerns::Thing."])
      end
    end

    context "when the gem has no Zeitwerk loader" do
      let(:entry_source) { "module MyGem; end\n" }

      it "says the loader could not be asked" do
        expect(advice.lines).to contain_exactly(could_not_ask)
      end
    end

    context "when the gem fails to load" do
      let(:entry_source) { %(raise "broken entry file"\n) }

      it "says the loader could not be asked" do
        expect(advice.lines).to contain_exactly(could_not_ask)
      end

      it "keeps the gem's backtrace off the terminal" do
        expect { advice.lines }.not_to output.to_stderr_from_any_process
      end
    end

    context "when the gem has a lockfile whose bundle can't be loaded" do
      before do
        Pathname("Gemfile").write(%(source "https://rubygems.org"\ngem "gempilot_no_such_gem"\n))
        Pathname("Gemfile.lock").write(<<~LOCK)
          GEM
            remote: https://rubygems.org/
            specs:
              gempilot_no_such_gem (1.0.0)

          PLATFORMS
            ruby

          DEPENDENCIES
            gempilot_no_such_gem
        LOCK
      end

      it "says the loader could not be asked, because the gem is loaded inside its bundle" do
        expect(advice.lines).to contain_exactly(could_not_ask)
      end
    end

    context "when the gem has a Gemfile but no lockfile" do
      before { Pathname("Gemfile").write(%(source "https://rubygems.org"\n)) }

      it "does not write a lockfile into the gem" do
        advice.lines
        expect(Pathname("Gemfile.lock")).not_to exist
      end

      it "still asks the loader" do
        expect(advice.lines.first).to include("to define MyGem::HtmlParser")
      end
    end
  end
end
