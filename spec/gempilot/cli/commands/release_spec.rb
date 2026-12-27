require "spec_helper"
require "stringio"

# rake release publishes the gem, so these run against a StubGateway.
RSpec.describe Gempilot::CLI::Commands::Release do
  include GemLayout

  subject(:command) { described_class.new(stdout: StringIO.new) }

  let(:stubs) { Gempilot::Shell::StubGateway.new }
  let(:rake_release) { ["bundle", "exec", "rake", "release"] }

  around do |example|
    Gempilot::Shell.with_gateway(stubs) { example.run }
  end

  before do
    write_gem("my_gem", "MyGem")
    stubs.stub(*rake_release)
  end

  it "runs rake release" do
    command.main([])
    expect(stubs).to be_ran(*rake_release)
  end

  it "runs rake outside gempilot's bundle" do
    command.main([])
    expect(stubs.invocations.last).to have_attributes(unbundled: true)
  end

  context "when rake release fails" do
    before { stubs.stub(*rake_release).to_return(exitstatus: 1) }

    it "exits 1" do
      expect(command.main([])).to eq(1)
    end
  end

  context "without a gemspec" do
    before { FileUtils.rm("my_gem.gemspec") }

    it "exits 1" do
      expect(command.main([])).to eq(1)
    end

    it "runs no command" do
      command.main([])
      expect(stubs.invocations).to be_empty
    end
  end
end
