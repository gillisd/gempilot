require "spec_helper"
require "stringio"

RSpec.describe Gempilot::CLI::Commands::New do
  include FileHelpers
  include GemLayout
  include ScaffoldHelpers

  subject(:command) { described_class.new(stdout:) }

  let(:stdout) { StringIO.new }

  # Runs the command inside +gem+, a directory below the example's working directory.
  def generate_in(gem, *arguments)
    Dir.chdir(gem) { command.main(arguments) }
  end

  context "when the gem's loader inflects its module (HTMLUtils in html_utils)" do
    before { scaffold_gem("html_utils", "--module", "HTMLUtils") }

    it "nests a bare class under the module as the gem's loader names it" do
      generate_in("html_utils", "class", "Parser")

      expect(read("html_utils/lib/html_utils/parser.rb")).to include("module HTMLUtils\n")
    end

    it "accepts the module as the root of a qualified class" do
      generate_in("html_utils", "class", "HTMLUtils::Parser")

      expect(Pathname("html_utils/lib/html_utils/parser.rb")).to exist
    end

    it "nests a command under the module as the gem's loader names it" do
      generate_in("html_utils", "command", "deploy")

      expect(read("html_utils/lib/html_utils/cli/commands/deploy.rb")).to include("module HTMLUtils\n")
    end
  end

  context "when the gem is an extension of a gem whose module is inflected (RSpec in rspec-foo)" do
    before { scaffold_gem("rspec-foo", "--module", "RSpec::Foo") }

    it "puts a sibling of the extension in the base gem's directory" do
      generate_in("rspec-foo", "class", "RSpec::Widget")

      expect(Pathname("rspec-foo/lib/rspec/widget.rb")).to exist
    end
  end

  context "when the gem can't be loaded to ask its loader for the module" do
    before do
      write_gem("my_gem", "MyGem")
      write_entry_file("my_gem", "module MyGem; end\n")
    end

    it "refuses to generate a class" do
      expect(command.main(%w[class Widget])).to eq(1)
    end

    it "says why" do
      command.main(%w[class Widget])

      expect(stdout.string).to include("my_gem did not load, or has no Zeitwerk loader")
    end

    it "refuses to generate a command" do
      expect(command.main(%w[command deploy])).to eq(1)
    end

    it "writes nothing before refusing" do
      command.main(%w[command deploy])

      expect(Pathname("lib/my_gem/cli")).not_to exist
    end
  end

  describe "input that can't be generated" do
    before { write_gem("my-gem", "My", "Gem") }

    it "refuses the gem's own module, whose file is the entry point" do
      expect(command.main(%w[class My::Gem])).to eq(1)
    end

    it "says the module is the gem's own" do
      command.main(%w[class My::Gem])

      expect(stdout.string).to include("My::Gem is the gem's own module")
    end

    it "refuses a name Ruby does not accept as a constant" do
      expect(command.main(%w[class foo_bar])).to eq(1)
    end

    it "refuses a dangling namespace, which would overwrite the base gem's file" do
      expect(command.main(%w[class My::])).to eq(1)
    end

    it "refuses a command whose name can't be a constant" do
      expect(command.main(%w[command 2fa])).to eq(1)
    end
  end

  describe "command names" do
    before { write_gem("my_gem", "MyGem") }

    it "names the class the way CommandKit will look it up from the file name" do
      command.main(%w[command HTMLExport])

      expect(read("lib/my_gem/cli/commands/html_export.rb")).to include("class HtmlExport < Command")
    end

    it "describes the command by the name CommandKit gives it" do
      command.main(%w[command html_export])

      expect(read("lib/my_gem/cli/commands/html_export.rb")).to include("the html-export command")
    end

    context "when the gem's own module is CLI" do
      before { scaffold_gem("cli") }

      it "still nests the command under the gem's CLI namespace" do
        generate_in("cli", "command", "deploy")

        expect(Pathname("cli/lib/cli/cli/commands/deploy.rb")).to exist
      end
    end
  end

  describe "inflection advice" do
    before { write_gem("my_gem", "MyGem") }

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
