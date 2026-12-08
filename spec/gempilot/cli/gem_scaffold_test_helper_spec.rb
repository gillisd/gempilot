require "spec_helper"
require "stringio"

RSpec.describe Gempilot::CLI::GemScaffold do
  include FileHelpers
  include ScaffoldHelpers

  subject(:command) { described_class.new(stdout: StringIO.new) }

  describe "generated minitest test_helper" do
    let(:test_helper) { read("test_gem/test/test_helper.rb") }
    let(:guarded_reporters) do
      <<~RUBY.chomp
        unless ENV["RM_INFO"]
          require "minitest/reporters"
          Minitest::Reporters.use! [Minitest::Reporters::DefaultReporter.new(color: true)]
        end
      RUBY
    end

    before { scaffold("test_gem") }

    it "activates reporters only when RM_INFO is absent" do
      expect(test_helper).to include(guarded_reporters)
    end

    it "still disables autoloaded plugins outside RubyMine" do
      expect(test_helper).to include('ENV["MT_NO_PLUGINS"] = "1" unless ENV["RM_INFO"]')
    end
  end
end
