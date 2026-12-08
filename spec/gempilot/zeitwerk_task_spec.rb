require "spec_helper"

# Runs the real tasks, which load each fixture gem in a child Ruby.
RSpec.describe Gempilot::ZeitwerkTask do
  include FileUtils
  include GemLayout
  include RakeSandbox

  subject(:zeitwerk_task) { described_class.new(root:) }

  let(:root) { Dir.pwd }
  let(:gem_name) { "my_gem" }
  let(:module_name) { "MyGem" }
  let(:entry_options) { {} }
  let(:entry_source) { zeitwerk_entry(*module_name.split("::"), **entry_options) }

  def write_gem_at_root
    mkdir_p(root)
    Dir.chdir(root) { write_gem(gem_name, *module_name.split("::"), version: "1.0.0", entry: entry_source) }
  end

  # Matches a zeitwerk:all row: the constant, then the file it is expected in.
  def row(cpath, path) = /^#{Regexp.escape(cpath)}\s+\S*#{Regexp.escape(path)}$/

  def all_files_loaded = output(a_string_including("All files loaded successfully")).to_stdout_from_any_process

  def fail_expecting(constant)
    raise_error(Gempilot::Shell::CommandFailed)
      .and output(a_string_including("to define constant #{constant}")).to_stderr_from_any_process
  end

  before do
    write_gem_at_root
    zeitwerk_task
  end

  describe "task definitions" do
    it "defines zeitwerk:validate" do
      expect(Rake::Task).to be_task_defined("zeitwerk:validate")
    end

    it "defines zeitwerk:all" do
      expect(Rake::Task).to be_task_defined("zeitwerk:all")
    end
  end

  describe "zeitwerk:validate" do
    subject(:task) { Rake::Task["zeitwerk:validate"] }

    it "passes for a conventionally-named gem" do
      expect { task.invoke }.to all_files_loaded
    end

    context "when a file breaks the naming convention" do
      before { write_file("lib/my_gem/oops.rb", "module MyGem; class Correct; end; end\n") }

      it "fails with Zeitwerk's error" do
        expect { task.invoke }.to fail_expecting("MyGem::Oops")
      end
    end

    context "when root is a relative path containing a quote" do
      let(:root) { "o'brien" }

      it "passes" do
        expect { task.invoke }.to all_files_loaded
      end
    end

    context "when the gem does not use Zeitwerk" do
      let(:entry_source) { loaderless_entry("MyGem") }

      it "fails, naming the lib directory it searched" do
        message = "Zeitwerk: no loader has a root directory under #{Pathname("lib").realpath}\n"

        expect { task.invoke }
          .to raise_error(Gempilot::Shell::CommandFailed)
          .and output(a_string_including(message)).to_stderr_from_any_process
      end
    end
  end

  describe "zeitwerk:all" do
    subject(:task) { Rake::Task["zeitwerk:all"] }

    it "lists each constant with its file" do
      expect { task.invoke }.to output(row("MyGem::VERSION", "/lib/my_gem/version.rb")).to_stdout_from_any_process
    end
  end

  context "when the gem's loader inflects its module (HTMLUtils in html_utils)" do
    let(:gem_name) { "html_utils" }
    let(:module_name) { "HTMLUtils" }
    let(:entry_options) { { configuration: inflect("html_utils" => "HTMLUtils") } }

    describe "zeitwerk:validate" do
      subject(:task) { Rake::Task["zeitwerk:validate"] }

      it "passes when every file matches the gem's inflections" do
        write_file("lib/html_utils/parser.rb", "module HTMLUtils; class Parser; end; end\n")

        expect { task.invoke }.to all_files_loaded
      end

      it "fails when a file defines its constant under the default inflection" do
        write_file("lib/html_utils/parser.rb", "module HtmlUtils; class Parser; end; end\n")

        expect { task.invoke }.to fail_expecting("HTMLUtils::Parser")
      end
    end

    describe "zeitwerk:all" do
      subject(:task) { Rake::Task["zeitwerk:all"] }

      it "lists constants under the inflected module" do
        expect { task.invoke }
          .to output(row("HTMLUtils::VERSION", "/lib/html_utils/version.rb")).to_stdout_from_any_process
      end
    end
  end

  context "when a dependency also uses Zeitwerk" do
    let(:entry_options) { { before: %(require_relative "../dep/other") } }

    before do
      write_file("dep/other.rb", zeitwerk_entry("Other"))
      write_file("dep/other/thing.rb", "module Other; class Thing; end; end\n")
    end

    describe "zeitwerk:validate" do
      subject(:task) { Rake::Task["zeitwerk:validate"] }

      it "validates the gem's own files" do
        write_file("lib/my_gem/oops.rb", "module MyGem; class Correct; end; end\n")

        expect { task.invoke }.to fail_expecting("MyGem::Oops")
      end
    end

    describe "zeitwerk:all" do
      subject(:task) { Rake::Task["zeitwerk:all"] }

      it "lists the gem's constants" do
        expect { task.invoke }.to output(row("MyGem::VERSION", "/lib/my_gem/version.rb")).to_stdout_from_any_process
      end

      it "leaves out the dependency's constants" do
        expect { task.invoke }.not_to output(a_string_including("Other::Thing")).to_stdout_from_any_process
      end
    end
  end

  context "when the gem is an extension (foo-bar in lib/foo/bar.rb)" do
    let(:gem_name) { "foo-bar" }
    let(:module_name) { "Foo::Bar" }

    describe "zeitwerk:validate" do
      subject(:task) { Rake::Task["zeitwerk:validate"] }

      it "fails when a file breaks the naming convention" do
        write_file("lib/foo/bar/oops.rb", "module Foo; module Bar; class Correct; end; end; end\n")

        expect { task.invoke }.to fail_expecting("Foo::Bar::Oops")
      end
    end

    describe "zeitwerk:all" do
      subject(:task) { Rake::Task["zeitwerk:all"] }

      it "lists constants under the extension's namespace" do
        expect { task.invoke }
          .to output(row("Foo::Bar::VERSION", "/lib/foo/bar/version.rb")).to_stdout_from_any_process
      end
    end
  end
end
