require "spec_helper"

# Loads a real gem in a real child Ruby.
RSpec.describe Gempilot::GemLoaders do
  include FileUtils
  include GemLayout

  subject(:gem_loaders) { described_class.new(project) }

  let(:project) { Gempilot::Project.new("my_gem") }
  let(:entry_source) { %(require "zeitwerk"\nmodule MyGem\n  Zeitwerk::Loader.for_gem.setup\nend\n) }

  around do |example|
    Dir.mktmpdir("gem_loaders_spec") { |dir| Dir.chdir(dir) { example.run } }
  end

  before do
    mkdir_p("my_gem")
    Dir.chdir("my_gem") do
      write_version_file("my_gem", "MyGem")
      File.write("lib/my_gem.rb", entry_source)
    end
  end

  describe "#capture" do
    it "gives the script the gem's loaders" do
      expect(gem_loaders.capture("puts loaders.flat_map(&:dirs)").output).to eq("#{File.realpath("my_gem/lib")}\n")
    end

    it "gives the script its extra arguments" do
      expect(gem_loaders.capture("puts arguments.inspect", "one", "two").output).to eq(%(["one", "two"]\n))
    end

    context "when the gem has no Zeitwerk loader" do
      let(:entry_source) { "module MyGem; end\n" }

      it "fails" do
        expect(described_class.new(project, quiet: true).capture("puts loaders.size")).not_to be_success
      end
    end

    context "when quiet" do
      subject(:gem_loaders) { described_class.new(project, quiet: true) }

      it "discards what the script writes to standard error" do
        expect { gem_loaders.capture("warn 'noise'") }.not_to output.to_stderr_from_any_process
      end
    end

    context "when bundled, with a bundle that can't be loaded" do
      subject(:gem_loaders) { described_class.new(project, bundled: true, quiet: true) }

      before do
        File.write("my_gem/Gemfile", %(source "https://rubygems.org"\ngem "gempilot_no_such_gem"\n))
        File.write("my_gem/Gemfile.lock", <<~LOCK)
          GEM
            remote: https://rubygems.org/
            specs:
              gempilot_no_such_gem (1.0.0)

          PLATFORMS
            ruby

          DEPENDENCIES
            gempilot_no_such_gem
        LOCK
      end

      it "fails, because it loads the gem's own bundle wherever it is run from" do
        expect(gem_loaders.capture("puts loaders.size")).not_to be_success
      end
    end
  end

  describe "#run" do
    it "streams the script's output" do
      expect { gem_loaders.run("puts loaders.size") }.to output("1\n").to_stdout_from_any_process
    end

    it "raises when the script fails" do
      expect { described_class.new(project, quiet: true).run("abort") }.to raise_error(Gempilot::Shell::CommandFailed)
    end
  end
end
