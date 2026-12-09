require "spec_helper"
require "stringio"

# The gem's own Zeitwerk loader names everything gempilot new writes.
RSpec.describe Gempilot::CLI::Commands::New do
  include FileHelpers
  include GemLayout

  subject(:command) { described_class.new(stdin: StringIO.new, stdout:) }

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

      expect(stdout.string).to include("Zeitwerk reads lib/my_gem/htmlparser.rb as MyGem::Htmlparser, not MyGem::HTMLParser")
    end

    it "writes nothing" do
      command.main(%w[class HTMLParser])

      expect(Pathname("lib/my_gem/html_parser.rb")).not_to exist
    end
  end

  context "when the gem's loader collapses a directory" do
    before { write_gem("my_gem", "MyGem", configuration: %(loader.collapse("\#{__dir__}/my_gem/services"))) }

    it "refuses a constant under it, which the loader reads without that namespace", :aggregate_failures do
      write_file("lib/my_gem/services/existing.rb", "module MyGem; class Existing; end; end\n")

      expect(command.main(%w[class Services::Auth])).to eq(1)
      expect(Pathname("lib/my_gem/services/auth.rb")).not_to exist
    end
  end

  context "when two of the loader's inflections name the same constant" do
    before { write_gem("my_gem", "MyGem", configuration: inflect("xml" => "XML", "x_m_l" => "XML")) }

    it "refuses rather than pick one" do
      command.main(%w[class XML])

      expect(stdout.string).to include("both as XML")
    end
  end

  context "when the gem has only an entry file, no directory" do
    before do
      write_gem("my_gem", "MyGem")
      FileUtils.rm_rf("lib/my_gem")
    end

    it "still names the gem's module" do
      command.main(%w[class Widget])

      expect(read("lib/my_gem/widget.rb")).to include("module MyGem\n")
    end
  end

  context "when the gem's version file fails to load" do
    before do
      write_gem("my_gem", "MyGem")
      write_file("lib/my_gem/version.rb", %(require "gempilot_no_such_library"\n))
    end

    it "still generates, since it needs only the module" do
      command.main(%w[class Widget])

      expect(Pathname("lib/my_gem/widget.rb")).to exist
    end
  end

  it "refuses an empty namespace segment" do
    write_gem("my_gem", "MyGem")

    command.main(%w[class Foo::::Bar])

    expect(stdout.string).to include("Foo::::Bar is not a constant name.")
  end

  it "names a file across a digit the way Zeitwerk's default reads it back" do
    write_gem("my_gem", "MyGem")
    command.main(%w[class Base64Encoder])

    expect(Pathname("lib/my_gem/base64_encoder.rb")).to exist
  end

  it "says when the loader ignores the file a constant would go in" do
    write_gem("my_gem", "MyGem", configuration: %(loader.ignore("\#{__dir__}/my_gem/legacy.rb")))
    write_file("lib/my_gem/legacy.rb", "# not loaded\n")
    command.main(%w[class Legacy])

    expect(stdout.string).to include("as nothing (it is ignored)")
  end

  it "accepts a non-ASCII constant Zeitwerk reads back" do
    write_gem("my_gem", "MyGem")
    command.main(%w[class Café])

    expect(Pathname("lib/my_gem/café.rb")).to exist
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

    it "names the class for a file name the way the loader reads it" do
      write_gem("my_gem", "MyGem", configuration: inflect("cli" => "CLI", "html_export" => "HTMLExport"))
      command.main(%w[command html_export])

      expect(read("lib/my_gem/cli/commands/html_export.rb")).to include("class HTMLExport < Command")
    end

    it "names the file for a constant the way the loader's inflections map it" do
      write_gem("my_gem", "MyGem", configuration: inflect("cli" => "CLI", "html_export" => "HTMLExport"))
      command.main(%w[command HTMLExport])

      expect(Pathname("lib/my_gem/cli/commands/html_export.rb")).to exist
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
