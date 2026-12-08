require "spec_helper"

# Loads a real gem in a real child Ruby.
RSpec.describe Gempilot::GemLoaders, :tmpdir do
  include GemLayout

  subject(:gem_loaders) { described_class.new(project, quiet:) }

  let(:project) { Gempilot::Project.new(Dir.pwd) }
  let(:quiet) { false }

  before { write_gem("my_gem", "MyGem") }

  describe "#ask" do
    it "answers with what the question evaluates to, given the gem's loaders" do
      expect(gem_loaders.ask("loaders.flat_map(&:dirs)")).to eq([Pathname("lib").realpath.to_s])
    end

    it "gives the question its extra arguments" do
      expect(gem_loaders.ask("arguments", "one", "two")).to eq(%w[one two])
    end

    it "ignores what the gem prints while loading" do
      write_entry_file("my_gem", zeitwerk_entry("MyGem", configuration: 'print "loading..."'))

      expect(gem_loaders.ask("loaders.size")).to eq(1)
    end

    it "is not fooled by a gem that prints something shaped like an answer" do
      write_entry_file("my_gem", zeitwerk_entry("MyGem", configuration: %(puts '{"value": "forged"}')))

      expect(gem_loaders.ask("loaders.size")).to eq(1)
    end

    it "answers a question that spans lines and contains a percent sign" do
      expect(gem_loaders.ask("total = 7\ntotal % 4")).to eq(3)
    end

    it "runs from wherever the caller is, not only the gem's directory" do
      answer = gem_loaders.then { |loaders| Dir.chdir("lib") { loaders.ask("loaders.size") } }

      expect(answer).to eq(1)
    end

    it "runs the child in the gem's directory" do
      answer = gem_loaders.then { |loaders| Dir.chdir("lib") { loaders.ask("Dir.pwd") } }

      expect(answer).to eq(Pathname.pwd.realpath.to_s)
    end

    context "when the question exits" do
      let(:quiet) { true }

      it "raises Error saying so, since the gem did load" do
        expect { gem_loaders.ask("exit") }
          .to raise_error(described_class::Error, "the question ended the process without an answer")
      end
    end

    context "when the answer can't be written as JSON" do
      it "raises Error with the reason" do
        expect { gem_loaders.ask("Float::NAN") }.to raise_error(described_class::Error, /GeneratorError/)
      end
    end

    context "when the question raises" do
      it "raises Error with the reason" do
        expect { gem_loaders.ask('raise ArgumentError, "bad question"') }
          .to raise_error(described_class::Error, "ArgumentError: bad question")
      end
    end

    context "when the gem has no Zeitwerk loader" do
      let(:quiet) { true }

      before { write_entry_file("my_gem", loaderless_entry("MyGem")) }

      it "raises Error naming the gem" do
        expect { gem_loaders.ask("loaders.size") }
          .to raise_error(described_class::Error, "my_gem did not load, or set up no Zeitwerk loader")
      end
    end

    context "when quiet" do
      let(:quiet) { true }

      it "discards what the child writes to standard error" do
        expect { gem_loaders.ask("warn 'noise'") }.not_to output.to_stderr_from_any_process
      end
    end

    context "when the gem has a lockfile whose bundle can't be loaded" do
      let(:quiet) { true }

      before { write_unloadable_bundle }

      it "raises Error, because it loads the gem inside its own bundle" do
        expect { gem_loaders.ask("loaders.size") }.to raise_error(described_class::Error)
      end
    end

    context "when the gem has a bundle the caller is not running in" do
      before { write_loadable_bundle }

      it "enters the gem's bundle" do
        expect(gem_loaders.ask('ENV["BUNDLE_GEMFILE"]')).to eq(Pathname("Gemfile").realpath.to_s)
      end
    end

    context "when the caller already runs inside the gem's bundle" do
      around do |example|
        write_loadable_bundle
        saved = ENV.to_h.slice("BUNDLE_GEMFILE", "BUNDLE_WITHOUT")
        begin
          ENV.update("BUNDLE_GEMFILE" => Pathname("Gemfile").realpath.to_s, "BUNDLE_WITHOUT" => "extra")
          example.run
        ensure
          ENV.update("BUNDLE_GEMFILE" => saved["BUNDLE_GEMFILE"], "BUNDLE_WITHOUT" => saved["BUNDLE_WITHOUT"])
        end
      end

      it "keeps the caller's Bundler settings for the child" do
        expect(gem_loaders.ask('ENV["BUNDLE_WITHOUT"]')).to eq("extra")
      end
    end

    context "when the gem has a Gemfile but no lockfile" do
      before { write_file("Gemfile", %(source "https://rubygems.org"\n)) }

      it "answers without resolving a bundle" do
        expect(gem_loaders.ask("loaders.size")).to eq(1)
      end

      it "writes no lockfile into the gem" do
        gem_loaders.ask("loaders.size")

        expect(Pathname("Gemfile.lock")).not_to exist
      end
    end
  end

  describe "#run" do
    it "streams the script's output" do
      expect { gem_loaders.run("puts loaders.size") }.to output("1\n").to_stdout_from_any_process
    end

    context "when the script fails" do
      let(:quiet) { true }

      it "raises Shell::CommandFailed" do
        expect { gem_loaders.run("abort") }.to raise_error(Gempilot::Shell::CommandFailed)
      end

      it "names a one-line command, not the script's source" do
        expect { gem_loaders.run("abort") }
          .to raise_error(Gempilot::Shell::CommandFailed, satisfy("be one line") { it.lines.one? })
      end
    end
  end
end
