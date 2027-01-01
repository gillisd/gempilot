require "spec_helper"
require "stringio"

# Once standard input is exhausted (CI, </dev/null, a drained pipe), a prompt
# with a default takes it, and one without must stop the command instead of
# asking again forever.
RSpec.describe "Prompting with standard input closed", :tmpdir do
  include FileUtils
  include GemLayout

  let(:stderr) { StringIO.new }

  # Runs the command in a thread, so a prompt that asks forever fails the
  # example instead of hanging the suite.
  def main(command_class, argv, stdin: "")
    command = command_class.new(stdin: StringIO.new(stdin), stdout: StringIO.new, stderr:)
    thread = Thread.new { command.main(argv) }
    return thread.value if thread.join(10)

    thread.kill.join
    raise "#{command_class} kept prompting after standard input closed"
  end

  def unanswered(label)
    "can't ask for #{label}: stdin is closed; pass it on the command line (see --help)"
  end

  describe Gempilot::CLI::GemScaffold do
    let(:author) { ["--author", "A", "--email", "a@example.com"] }

    context "when only prompts with defaults are left" do
      let!(:status) { main(described_class, [*author, "--test", "minitest", "my_gem"]) }

      it "succeeds" do
        expect(status).to eq(0)
      end

      it "uses the default summary" do
        expect(File.read("my_gem/my_gem.gemspec")).to include('spec.summary = "A new Ruby gem"')
      end

      it "uses the default of a yes-or-no prompt" do
        expect(File).not_to exist("my_gem/exe")
      end
    end

    context "when a multiple-choice prompt is unanswered" do
      let!(:status) { main(described_class, [*author, "--no-exe", "--no-git", "my_gem"]) }

      it "exits with an error" do
        expect(status).to eq(1)
      end

      it "names the prompt it could not ask" do
        expect(stderr.string).to eq("gem_scaffold: #{unanswered("Test framework (minitest, rspec)")}\n")
      end

      it "writes no files" do
        expect(File).not_to exist("my_gem")
      end
    end

    context "when a required prompt is unanswered" do
      it "exits with an error naming the prompt", :aggregate_failures do
        expect(main(described_class, [*author, "--test", "minitest"])).to eq(1)
        expect(stderr.string).to eq("gem_scaffold: #{unanswered("Gem name")}\n")
      end
    end
  end

  describe Gempilot::CLI::Commands::New do
    before do
      mkdir_p("lib/my_gem")
      write_gem("my_gem", "MyGem")
    end

    it "exits with an error naming the menu", :aggregate_failures do
      expect(main(described_class, [])).to eq(1)
      expect(stderr.string).to eq("new: #{unanswered("Type (1, 2, 3)")}\n")
    end

    it "exits with an error naming a later required prompt", :aggregate_failures do
      expect(main(described_class, [], stdin: "1\n")).to eq(1)
      expect(stderr.string).to eq("new: #{unanswered("class")}\n")
    end
  end

  describe Gempilot::CLI::Commands::Destroy do
    before do
      mkdir_p("lib/my_gem")
      write_gem("my_gem", "MyGem")
    end

    it "exits with an error naming the menu", :aggregate_failures do
      expect(main(described_class, [])).to eq(1)
      expect(stderr.string).to eq("destroy: #{unanswered("Type (1, 2, 3)")}\n")
    end
  end
end
