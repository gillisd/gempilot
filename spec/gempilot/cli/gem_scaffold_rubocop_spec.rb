require "spec_helper"
require "stringio"

RSpec.describe Gempilot::CLI::GemScaffold do
  include FileHelpers
  include ScaffoldHelpers

  subject(:command) { described_class.new(stdout: stdout) }

  let(:stdout) { StringIO.new }

  describe "generated .rubocop.yml" do
    let(:rubocop_yml) { read("test_gem/.rubocop.yml") }

    before { scaffold("test_gem") }

    it "does not exclude core_ext" do
      expect(rubocop_yml).not_to include("core_ext")
    end

    it "does not exclude rakelib" do
      expect(rubocop_yml).not_to include("rakelib")
    end
  end
end
