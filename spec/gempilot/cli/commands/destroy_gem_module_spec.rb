require "spec_helper"
require "stringio"

RSpec.describe Gempilot::CLI::Commands::Destroy do
  include GemLayout
  include ScaffoldHelpers

  subject(:command) { described_class.new(stdout:) }

  let(:stdout) { StringIO.new }

  context "when the gem's module does not underscore to its require path (OAuth2 in oauth2)" do
    before do
      scaffold_gem("oauth2", "--module", "OAuth2")
      write_file("oauth2/lib/oauth2/token.rb", "# placeholder\n")
    end

    it "finds a class given with the module" do
      Dir.chdir("oauth2") { command.main(["class", "OAuth2::Token"]) }

      expect(Pathname("oauth2/lib/oauth2/token.rb")).not_to exist
    end

    it "finds a class given bare" do
      Dir.chdir("oauth2") { command.main(["class", "Token"]) }

      expect(Pathname("oauth2/lib/oauth2/token.rb")).not_to exist
    end
  end

  context "when the gem can't be loaded to ask its loader for the module" do
    before do
      write_gem("my_gem", "MyGem", entry: loaderless_entry("MyGem"))
      write_file("lib/my_gem/widget.rb", "# placeholder\n")
    end

    it "refuses to destroy a class" do
      expect(command.main(%w[class Widget])).to eq(1)
    end

    it "leaves the class file in place" do
      command.main(%w[class Widget])

      expect(Pathname("lib/my_gem/widget.rb")).to exist
    end

    it "refuses before asking what to destroy" do
      command.main([])

      expect(stdout.string).not_to include("What kind of component")
    end
  end

  context "when asked for the gem's own module" do
    before { write_gem("my-gem", "My", "Gem") }

    it "refuses" do
      expect(command.main(%w[module My::Gem])).to eq(1)
    end

    it "leaves the gem's entry file in place" do
      command.main(%w[module My::Gem])

      expect(Pathname("lib/my/gem.rb")).to exist
    end
  end

  describe "commands" do
    before do
      write_gem("my_gem", "MyGem")
      write_file("lib/my_gem/cli/commands/html_export.rb", "# placeholder\n")
      write_file("lib/my_gem/cli/commands/a_b.rb", "# placeholder\n")
      write_file("lib/my_gem/cli/commands/ab.rb", "# placeholder\n")
    end

    it "finds a command by the name gempilot new would give its file" do
      command.main(%w[command HTMLExport])

      expect(Pathname("lib/my_gem/cli/commands/html_export.rb")).not_to exist
    end

    it "removes the file CommandKit's inflector names, when camelizing would lose it" do
      command.main(%w[command a-b])

      expect(Pathname("lib/my_gem/cli/commands/a_b.rb")).not_to exist
    end

    it "leaves a different command's file alone" do
      command.main(%w[command a-b])

      expect(Pathname("lib/my_gem/cli/commands/ab.rb")).to exist
    end
  end
end
