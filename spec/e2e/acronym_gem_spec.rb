require "spec_helper"

# Runs the installed gempilot against a gem whose module (HTMLUtils) is not
# what its name (html_utils) camelizes to. Needs network access.
RSpec.describe "gempilot with an acronym module", :integration do
  include E2EHelpers
  include FileHelpers

  def new_class(constant)
    run("gempilot", "new", "class", constant, chdir: "html_utils")
  end

  before { create("html_utils", "--module", "HTMLUtils") }

  it "creates the gem under the given module" do
    expect(read("html_utils/lib/html_utils/version.rb")).to include("module HTMLUtils\n")
  end

  it "passes the new gem's own test suite and linter" do
    expect(rake(chdir: "html_utils")).to be_success
  end

  it "validates the loader" do
    expect(rake("zeitwerk:validate", chdir: "html_utils").output).to include("All files loaded successfully")
  end

  it "lists constants under the given module" do
    expect(rake("zeitwerk:all", chdir: "html_utils").output).to include("HTMLUtils::VERSION")
  end

  it "bumps the version" do
    run("gempilot", "bump", chdir: "html_utils")
    expect(read("html_utils/lib/html_utils/version.rb")).to include('VERSION = "0.0.2"')
  end

  describe "gempilot new" do
    it "generates a class under the given module" do
      new_class("Parser")
      expect(read("html_utils/lib/html_utils/parser.rb")).to include("module HTMLUtils\n")
    end

    it "leaves the loader valid after generating a conventionally-named class" do
      new_class("Parser")
      expect(rake("zeitwerk:validate", chdir: "html_utils")).to be_success
    end

    it "gives no advice for a conventionally-named class" do
      expect(new_class("Parser").output).not_to include("Zeitwerk")
    end

    it "names the inflection a generated command's namespace needs" do
      output = run("gempilot", "new", "command", "deploy", chdir: "html_utils").output
      expect(output).to include('loader.inflector.inflect("cli" => "CLI")')
    end

    it "names the inflection an acronym class needs, as the gem's loader sees it", :aggregate_failures do
      output = new_class("XMLParser").output
      expect(output).to include("to define HTMLUtils::XmlParser, not HTMLUtils::XMLParser")
      expect(output).to include('loader.inflector.inflect("xml_parser" => "XMLParser")')
    end
  end

  context "when the gem is an extension whose own module is an acronym" do
    before { create("html_utils-xml", "--module", "HTMLUtils::XML") }

    it "passes the new gem's own test suite and linter" do
      expect(rake(chdir: "html_utils-xml")).to be_success
    end

    it "lists constants under the given module" do
      expect(rake("zeitwerk:all", chdir: "html_utils-xml").output).to include("HTMLUtils::XML::VERSION")
    end
  end
end
