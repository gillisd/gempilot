require "spec_helper"
require "stringio"

# The gem's own Zeitwerk loader names everything gempilot new writes.
RSpec.describe Gempilot::CLI::Commands::New do
  include FileHelpers
  include GemLayout

  subject(:command) { described_class.new(stdout:) }

  let(:stdout) { StringIO.new }

  context "when the gem's loader inflects its module (HTMLUtils in html_utils)" do
    before { write_gem("html_utils", "HTMLUtils", configuration: inflect("html_utils" => "HTMLUtils")) }

    it "nests a class under the module the loader names" do
      command.main(%w[class Parser])

      expect(read("lib/html_utils/parser.rb")).to include("module HTMLUtils\n")
    end
  end

  context "when the gem's loader inflects the constant's file name" do
    before { write_gem("my_gem", "MyGem", configuration: inflect("parser_html" => "HTMLParser")) }

    it "writes the file the inflection names" do
      command.main(%w[class HTMLParser])

      expect(Pathname("lib/my_gem/parser_html.rb")).to exist
    end
  end

  context "when the gem's loader inflects a namespace" do
    before { write_gem("my_gem", "MyGem", configuration: inflect("api" => "API")) }

    it "writes the file in the directory the inflection names" do
      command.main(%w[class API::Client])

      expect(Pathname("lib/my_gem/api/client.rb")).to exist
    end
  end

  context "when nothing in the gem's loader reads a file as the constant" do
    before { write_gem("my_gem", "MyGem") }

    it "refuses" do
      expect(command.main(%w[class HTMLParser])).to eq(1)
    end

    it "says what Zeitwerk reads the file as" do
      command.main(%w[class HTMLParser])

      expect(stdout.string).to include("Zeitwerk reads html_parser as HtmlParser, not HTMLParser")
    end

    it "writes nothing" do
      command.main(%w[class HTMLParser])

      expect(Pathname("lib/my_gem/html_parser.rb")).not_to exist
    end
  end

  describe "commands" do
    it "writes a command when the gem's loader reads cli as CLI" do
      write_gem("my_gem", "MyGem", configuration: inflect("cli" => "CLI"))
      command.main(%w[command deploy])

      expect(Pathname("lib/my_gem/cli/commands/deploy.rb")).to exist
    end

    it "refuses a command when the gem's loader reads cli as Cli" do
      write_gem("my_gem", "MyGem")

      expect(command.main(%w[command deploy])).to eq(1)
    end
  end

  context "when the gem doesn't load" do
    before { write_gem("my_gem", "MyGem", entry: loaderless_entry("MyGem")) }

    it "refuses before asking anything" do
      command.main([])

      expect(stdout.string).to include("did not load, or set up no Zeitwerk loader")
    end
  end

  context "when asked for the gem's own namespace" do
    before { write_gem("my-gem", "My", "Gem") }

    it "refuses" do
      expect(command.main(%w[class My::Gem])).to eq(1)
    end
  end
end
