require "spec_helper"
require "stringio"

# A prompt that reads end-of-file (CI, a pipe, </dev/null) can never be
# answered, so the command must stop instead of asking again forever.
RSpec.describe "Prompting with standard input closed", :tmpdir do
  include FileUtils
  include GemLayout

  let(:stderr) { StringIO.new }

  # Runs the command in a thread, so a prompt that asks forever fails the
  # example instead of hanging the suite.
  def main(command_class, argv)
    command = command_class.new(stdin: StringIO.new, stdout: StringIO.new, stderr:)
    thread = Thread.new { command.main(argv) }
    return thread.value if thread.join(5)

    thread.kill
    raise "#{command_class} kept prompting after standard input closed"
  end

  describe Gempilot::CLI::GemScaffold do
    let(:answered) { ["--author", "A", "--email", "a@example.com", "--summary", "s", "--no-exe", "--no-git"] }

    context "when a multiple-choice prompt is unanswered" do
      let!(:status) { main(described_class, [*answered, "my_gem"]) }

      it "exits with an error" do
        expect(status).to eq(1)
      end

      it "names the prompt it could not ask" do
        expect(stderr.string).to include("Test framework").and include("standard input is closed")
      end

      it "writes no files" do
        expect(File).not_to exist("my_gem")
      end
    end

    context "when a required prompt is unanswered" do
      it "exits with an error naming the prompt", :aggregate_failures do
        expect(main(described_class, [*answered, "--test", "minitest"])).to eq(1)
        expect(stderr.string).to include("Gem name")
      end
    end
  end

  describe Gempilot::CLI::Commands::New do
    before do
      mkdir_p("lib/my_gem")
      write_gem("my_gem", "MyGem")
    end

    it "exits with an error naming the prompt", :aggregate_failures do
      expect(main(described_class, [])).to eq(1)
      expect(stderr.string).to include("Type")
    end
  end

  describe Gempilot::CLI::Commands::Destroy do
    before do
      mkdir_p("lib/my_gem")
      write_gem("my_gem", "MyGem")
    end

    it "exits with an error naming the prompt", :aggregate_failures do
      expect(main(described_class, [])).to eq(1)
      expect(stderr.string).to include("Type")
    end
  end
end
