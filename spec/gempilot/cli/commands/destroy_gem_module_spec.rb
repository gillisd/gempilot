require "spec_helper"
require "stringio"

RSpec.describe Gempilot::CLI::Commands::Destroy do
  include FileUtils
  include GemLayout

  subject(:command) { described_class.new(stdout: StringIO.new) }

  def write_source(path)
    Pathname(path).tap { it.dirname.mkpath }.write("# placeholder\n")
  end

  context "when the gem's module does not underscore to its require path (OAuth2 in oauth2)" do
    before do
      write_gem("oauth2", "OAuth2")
      write_source("lib/oauth2/token.rb")
    end

    it "finds a class given with the module" do
      command.main(%w[class OAuth2::Token])

      expect(Pathname("lib/oauth2/token.rb")).not_to exist
    end

    it "finds a class given bare" do
      command.main(%w[class Token])

      expect(Pathname("lib/oauth2/token.rb")).not_to exist
    end
  end

  context "when the gem has no version file to read its module from" do
    before do
      Pathname("my_gem.gemspec").write('Gem::Specification.new { |s| s.name = "my_gem" }')
      write_source("lib/my_gem/widget.rb")
      write_source("lib/my_gem/cli/commands/deploy.rb")
    end

    it "refuses to destroy a class" do
      expect(command.main(%w[class Widget])).to eq(1)
    end

    it "leaves the class file in place" do
      command.main(%w[class Widget])

      expect(Pathname("lib/my_gem/widget.rb")).to exist
    end

    it "still destroys a command, which needs no module" do
      command.main(%w[command deploy])

      expect(Pathname("lib/my_gem/cli/commands/deploy.rb")).not_to exist
    end
  end

  context "when asked for the gem's own module" do
    before do
      write_gem("my-gem", "My", "Gem")
      write_source("lib/my/gem.rb")
    end

    it "refuses" do
      expect(command.main(%w[module My::Gem])).to eq(1)
    end

    it "leaves the gem's entry file in place" do
      command.main(%w[module My::Gem])

      expect(Pathname("lib/my/gem.rb")).to exist
    end
  end
end
