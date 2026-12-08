require "spec_helper"
require "stringio"

# The gem's own Zeitwerk loader names everything gempilot destroy removes.
RSpec.describe Gempilot::CLI::Commands::Destroy do
  include GemLayout

  subject(:command) { described_class.new(stdout: StringIO.new) }

  context "when the gem's loader inflects the constant's file name" do
    before do
      write_gem("my_gem", "MyGem", configuration: inflect("parser_html" => "HTMLParser"))
      write_file("lib/my_gem/parser_html.rb", "# placeholder\n")
    end

    it "removes the file the inflection names" do
      command.main(%w[class HTMLParser])

      expect(Pathname("lib/my_gem/parser_html.rb")).not_to exist
    end
  end

  context "when the gem doesn't load" do
    before do
      write_gem("my_gem", "MyGem", entry: loaderless_entry("MyGem"))
      write_file("lib/my_gem/widget.rb", "# placeholder\n")
    end

    it "refuses and leaves the file in place", :aggregate_failures do
      expect(command.main(%w[class Widget])).to eq(1)
      expect(Pathname("lib/my_gem/widget.rb")).to exist
    end
  end
end
