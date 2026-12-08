require "spec_helper"
require "stringio"

RSpec.describe Gempilot::CLI::Commands::New do
  include FileUtils
  include FileHelpers
  include GemLayout

  subject(:command) { described_class.new(stdout:) }

  let(:stdout) { StringIO.new }

  context "when the gem's module is not what its name camelizes to (HTMLUtils in html_utils)" do
    before { write_gem("html_utils", "HTMLUtils") }

    it "nests a bare class under the module as the gem spells it" do
      command.main(%w[class Parser])

      expect(read("lib/html_utils/parser.rb")).to include("module HTMLUtils\n")
    end

    it "accepts the module as the root of a qualified class" do
      command.main(%w[class HTMLUtils::Parser])

      expect(Pathname("lib/html_utils/parser.rb")).to exist
    end

    it "nests a command under the module as the gem spells it" do
      command.main(%w[command deploy])

      expect(read("lib/html_utils/cli/commands/deploy.rb")).to include("module HTMLUtils\n")
    end
  end

  context "when the gem has no version file to read its module from" do
    before do
      Pathname("my_gem.gemspec").write('Gem::Specification.new { |s| s.name = "my_gem" }')
      mkdir_p("lib/my_gem")
    end

    it "refuses to generate a class" do
      expect(command.main(%w[class Widget])).to eq(1)
    end

    it "names the missing file" do
      command.main(%w[class Widget])

      expect(stdout.string).to include("lib/my_gem/version.rb")
    end

    it "refuses to generate a command" do
      expect(command.main(%w[command deploy])).to eq(1)
    end

    it "writes nothing before refusing" do
      command.main(%w[command deploy])

      expect(Pathname("lib/my_gem")).to be_empty
    end
  end

  context "when asked for the gem's own module" do
    before { write_gem("my-gem", "My", "Gem") }

    it "refuses" do
      expect(command.main(%w[class My::Gem])).to eq(1)
    end

    it "says why" do
      command.main(%w[class My::Gem])

      expect(stdout.string).to include("My::Gem is the gem's own module")
    end
  end

  describe "command names" do
    before { write_gem("my_gem", "MyGem") }

    it "keeps a name given as a constant" do
      command.main(%w[command HTMLExport])

      expect(read("lib/my_gem/cli/commands/html_export.rb")).to include("class HTMLExport < Command")
    end

    it "camelizes a name given in snake case" do
      command.main(%w[command html_export])

      expect(read("lib/my_gem/cli/commands/html_export.rb")).to include("class HtmlExport < Command")
    end
  end

  describe "inflection advice" do
    before do
      write_gem("my_gem", "MyGem")
      Pathname("lib/my_gem.rb").write(%(require "zeitwerk"\nmodule MyGem\n  Zeitwerk::Loader.for_gem.setup\nend\n))
    end

    it "follows a class the gem's loader reads differently" do
      command.main(%w[class HTMLParser])

      expect(stdout.string).to include('loader.inflector.inflect("html_parser" => "HTMLParser")')
    end

    it "follows a module the gem's loader reads differently" do
      command.main(%w[module API])

      expect(stdout.string).to include('loader.inflector.inflect("api" => "API")')
    end

    it "follows a command, whose CLI namespace the gem's loader reads differently" do
      command.main(%w[command deploy])

      expect(stdout.string).to include('loader.inflector.inflect("cli" => "CLI")')
    end

    it "is not given for a class the gem's loader reads as written" do
      command.main(%w[class Services::TokenValidator])

      expect(stdout.string).not_to include("Zeitwerk")
    end
  end
end
