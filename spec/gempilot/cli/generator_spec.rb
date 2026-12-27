require "spec_helper"
require "stringio"

RSpec.describe Gempilot::CLI::Generator, :tmpdir do
  include FileHelpers

  subject(:generator) { generator_class.new(stdout:) }

  let(:stdout) { StringIO.new }
  let(:gem_templates) { File.join(Gempilot::ROOT, "data", "templates", "gem") }
  let(:generator_class) do
    stub_const("TestGenerator", Class.new(Gempilot::CLI::Command)).tap do |command|
      command.include(described_class)
      command.template_dir(gem_templates)
    end
  end

  describe "#template_dir" do
    it "is the directory the class sets" do
      expect(generator.template_dir).to eq(gem_templates)
    end
  end

  describe "#mkdir" do
    before { generator.mkdir("new_dir") }

    it "creates the directory" do
      expect(Pathname("new_dir")).to be_directory
    end

    it "prints the action" do
      expect(stdout.string).to include("mkdir")
    end
  end

  describe "#touch" do
    it "creates the file" do
      generator.touch("new_file")
      expect(File).to exist("new_file")
    end
  end

  describe "#cp" do
    it "copies a file from the template directory", :aggregate_failures do
      generator.cp("dotfiles/rubocop.yml.erb", ".rubocop.yml")
      expect(File).to exist(".rubocop.yml")
      expect(read(".rubocop.yml")).not_to be_empty
    end
  end

  describe "#erb" do
    before do
      generator.instance_variable_set(:@gem_name, "test_gem")
      generator.instance_variable_set(:@module_name, "TestGem")
      generator.instance_variable_set(:@module_parts, ["TestGem"])
      generator.instance_variable_set(:@ruby_version, "3.4.8")
    end

    it "renders a template", :aggregate_failures do
      generator.erb("lib/gem_name/version.rb.erb", "version.rb")
      expect(read("version.rb")).to include("module TestGem")
      expect(read("version.rb")).to include('VERSION = "0.0.1"')
    end
  end

  describe "#chmod" do
    it "changes the file's permissions" do
      File.write("script", "#!/bin/sh\n")
      generator.chmod("+x", "script")
      expect(Pathname("script")).to be_executable
    end
  end

  describe "#run_command" do
    it "runs the command" do
      generator.run_command(RbConfig.ruby, "-e", "File.write('ran', '')")
      expect(File).to exist("ran")
    end

    it "prints the action" do
      generator.run_command("true")
      expect(stdout.string).to include("run")
    end

    it "raises when the command fails" do
      expect { generator.run_command("false") }.to raise_error(Gempilot::Shell::CommandFailed)
    end
  end

  describe "#create_file" do
    it "writes the content", :aggregate_failures do
      generator.create_file("test_output.rb", "# hello\n")
      expect(File).to exist("test_output.rb")
      expect(read("test_output.rb")).to eq("# hello\n")
    end
  end
end
