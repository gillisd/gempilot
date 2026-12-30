require "spec_helper"
require "stringio"

# Gempilot::CLI::Command#ask replaces CommandKit's for every prompt, so the
# answers a person types must still work: Enter takes the default, a required
# prompt asks again, and a menu asks again after an invalid choice.
RSpec.describe "Answering gempilot create's prompts", :tmpdir do
  let(:stdout) { StringIO.new }
  let(:stderr) { StringIO.new }

  def create(keystrokes, *argv)
    command = Gempilot::CLI::GemScaffold.new(stdin: StringIO.new(keystrokes), stdout:, stderr:)
    command.main(["--author", "A", "--email", "a@example.com", "--no-git", *argv])
  end

  context "when Enter is pressed at prompts with defaults" do
    before { create("\n\n", "--test", "minitest", "my_gem") }

    it "uses the default summary" do
      expect(File.read("my_gem/my_gem.gemspec")).to include('spec.summary = "A new Ruby gem"')
    end

    it "uses the default of a yes-or-no prompt" do
      expect(File).not_to exist("my_gem/exe")
    end
  end

  context "when a yes-or-no prompt is answered" do
    before { create("s\ny\n", "--test", "minitest", "my_gem") }

    it "uses the answer" do
      expect(File).to exist("my_gem/exe/my_gem")
    end
  end

  context "when Enter is pressed at a required prompt" do
    before { create("\nmy_gem\n", "--summary", "s", "--test", "minitest", "--no-exe") }

    it "asks again" do
      expect(stdout.string.scan("Gem name:").size).to eq(2)
    end

    it "uses the answer that follows" do
      expect(File).to exist("my_gem/my_gem.gemspec")
    end
  end

  context "when a menu gets an invalid choice" do
    before { create("bogus\nrspec\n", "--summary", "s", "--no-exe", "my_gem") }

    it "says the choice is invalid" do
      expect(stderr.string).to include("Invalid selection: bogus")
    end

    it "uses the valid choice that follows" do
      expect(File).to exist("my_gem/spec/spec_helper.rb")
    end
  end
end
