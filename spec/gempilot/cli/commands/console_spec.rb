require "spec_helper"
require "stringio"

# Console replaces the current process, so these run against a StubGateway.
RSpec.describe Gempilot::CLI::Commands::Console do
  include GemLayout

  subject(:command) { described_class.new(stdout: StringIO.new) }

  let(:stubs) { Gempilot::Shell::StubGateway.new }
  let(:console_path) { File.join(Dir.pwd, "bin", "console") }

  around do |example|
    Gempilot::Shell.with_gateway(stubs) { example.run }
  end

  before do
    write_gem("my_gem", "MyGem")
    stubs.stub(console_path)
  end

  context "without a gemspec" do
    before do
      write_file("bin/console")
      FileUtils.rm("my_gem.gemspec")
    end

    it "exits 1" do
      expect(command.main([])).to eq(1)
    end
  end

  context "without bin/console" do
    it "exits 1" do
      expect(command.main([])).to eq(1)
    end
  end

  context "with bin/console" do
    before { write_file("bin/console", "#!/usr/bin/env ruby\n") }

    it "launches it outside gempilot's bundle", :aggregate_failures do
      expect(command.main([])).to eq(0)
      expect(stubs.invocations.last).to have_attributes(command: [console_path], unbundled: true)
    end
  end
end
