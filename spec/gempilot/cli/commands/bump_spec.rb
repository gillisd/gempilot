require "spec_helper"
require "stringio"

# These run against a StubGateway: only the stubbed rake commands may run.
RSpec.describe Gempilot::CLI::Commands::Bump do
  include GemLayout

  subject(:command) { described_class.new(stdout: StringIO.new) }

  let(:stubs) { Gempilot::Shell::StubGateway.new }

  around do |example|
    Gempilot::Shell.with_gateway(stubs) { example.run }
  end

  before { write_gem("my_gem", "MyGem", version: "1.2.3") }

  context "without a gemspec" do
    before do
      stubs.stub("bundle", "exec", "rake", "version:bump[patch]")
      FileUtils.rm("my_gem.gemspec")
    end

    it "exits 1" do
      expect(command.main([])).to eq(1)
    end
  end

  context "with an unknown segment" do
    before { stubs.stub("bundle", "exec", "rake", "version:bump[hotfix]") }

    it "exits 1" do
      expect(command.main(["hotfix"])).to eq(1)
    end

    it "runs no command" do
      command.main(["hotfix"])
      expect(stubs.invocations).to be_empty
    end
  end

  context "when the rake task fails" do
    let(:rake) { ["bundle", "exec", "rake", "version:bump[minor]"] }

    before { stubs.stub(*rake).to_return(exitstatus: 1) }

    it "exits 1", :aggregate_failures do
      expect(command.main(["minor"])).to eq(1)
      expect(stubs).to be_ran(*rake)
    end
  end
end
