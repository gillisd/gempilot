require "spec_helper"

RSpec.describe Gempilot::CLI::GemScaffold do
  include FileHelpers
  include ScaffoldHelpers

  def select_with_leading_blank_line(*paths)
    paths.select { read(it).start_with?("\n") }
  end

  describe "generated layout" do
    context "with a minitest gem" do
      before { scaffold("test_gem") }

      it "creates the gem's directories" do
        directories = ["test_gem", "test_gem/lib", "test_gem/lib/test_gem", "test_gem/test", "test_gem/bin"]
        expect(directories.map { Pathname(it) }).to all(be_directory)
      end

      it "makes the bin scripts executable" do
        expect([Pathname("test_gem/bin/console"), Pathname("test_gem/bin/setup")]).to all(be_executable)
      end

      it "creates the config files" do
        files = ["test_gem/.rubocop.yml", "test_gem/.gitignore", "test_gem/.ruby-version"]
        expect(files.map { Pathname(it) }).to all(exist)
      end

      it "creates no rakelib directory" do
        expect(Pathname("test_gem/rakelib")).not_to be_directory
      end

      it "creates no version.rake" do
        expect(Pathname("test_gem/rakelib/version.rake")).not_to exist
      end

      it "starts no generated file with a blank line" do
        files = ["test_gem/lib/test_gem.rb", "test_gem/lib/test_gem/version.rb", "test_gem/test/test_helper.rb",
                 "test_gem/test/test_gem_test.rb", "test_gem/test_gem.gemspec"]
        expect(select_with_leading_blank_line(*files)).to be_empty
      end
    end

    context "with --exe" do
      before { scaffold("test_gem", "--exe") }

      it "creates an executable named after the gem", :aggregate_failures do
        expect(Pathname("test_gem/exe")).to be_directory
        expect(Pathname("test_gem/exe/test_gem")).to exist
        expect(Pathname("test_gem/exe/test_gem")).to be_executable
      end
    end

    context "with an rspec gem" do
      before { scaffold("test_gem", "--test", "rspec") }

      it "creates spec/ instead of test/", :aggregate_failures do
        expect(Pathname("test_gem/spec")).to be_directory
        expect(Pathname("test_gem/test")).not_to be_directory
      end

      it "creates the spec files and .rspec" do
        files = ["test_gem/spec/spec_helper.rb", "test_gem/spec/test_gem_spec.rb", "test_gem/.rspec"]
        expect(files.map { Pathname(it) }).to all(exist)
      end

      it "starts no generated file with a blank line" do
        expect(select_with_leading_blank_line("test_gem/lib/test_gem.rb", "test_gem/test_gem.gemspec")).to be_empty
      end
    end

    context "with a hyphenated gem" do
      let(:lib) { Pathname("gempilot-encryption/lib/gempilot") }

      before { scaffold("gempilot-encryption") }

      it "nests lib by namespace", :aggregate_failures do
        expect([lib, lib / "encryption"]).to all(be_directory)
        expect([lib / "encryption.rb", lib / "encryption/version.rb"]).to all(exist)
      end
    end
  end
end
