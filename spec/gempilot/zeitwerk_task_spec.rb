require "spec_helper"

RSpec.describe Gempilot::ZeitwerkTask do
  include FileUtils
  include RakeSandbox

  let(:root) { Dir.pwd }
  let(:gem_name) { "my_gem" }
  let(:require_path) { gem_name }
  let(:module_name) { "MyGem" }
  let(:entry_source) do
    <<~RUBY
      require "zeitwerk"
      module #{module_name}
        LOADER = Zeitwerk::Loader.for_gem.tap(&:setup)
      end
    RUBY
  end

  def write_gem
    mkdir_p(root)
    Dir.chdir(root) do
      mkdir_p("lib/#{require_path}")
      File.write("#{gem_name}.gemspec", %(Gem::Specification.new { |s| s.name = "#{gem_name}" }))
      File.write("lib/#{require_path}.rb", entry_source)
      File.write("lib/#{require_path}/version.rb", %(module #{module_name}\n  VERSION = "1.0.0".freeze\nend\n))
    end
  end

  ## Matches a zeitwerk:all row: the constant, then the file it is expected in.
  def row(cpath, path) = /^#{Regexp.escape(cpath)}\s+\S*#{Regexp.escape(path)}$/

  before do
    write_gem
    described_class.new(root:)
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
      expect { task.invoke }.not_to raise_error
    end

    context "when a file breaks the naming convention" do
      before { File.write("lib/my_gem/oops.rb", "module MyGem; class Correct; end; end\n") }

      it "fails with Zeitwerk's error" do
        expect { task.invoke }
          .to raise_error(Gempilot::Shell::CommandFailed)
          .and output(a_string_including("oops.rb to define constant MyGem::Oops")).to_stderr_from_any_process
      end
    end
  end

  describe "zeitwerk:all" do
    subject(:task) { Rake::Task["zeitwerk:all"] }

    it "lists each constant with its file" do
      expect { task.invoke }
        .to output(row("MyGem::VERSION", "/lib/my_gem/version.rb")).to_stdout_from_any_process
    end
  end

  context "when the gem's module is an acronym (HTMLUtils in html_utils.rb)" do
    let(:gem_name) { "html_utils" }
    let(:module_name) { "HTMLUtils" }
    let(:entry_source) do
      <<~RUBY
        require "zeitwerk"
        module HTMLUtils
          LOADER = Zeitwerk::Loader.for_gem.tap do |loader|
            loader.inflector.inflect("html_utils" => "HTMLUtils")
            loader.setup
          end
        end
      RUBY
    end

    describe "zeitwerk:validate" do
      subject(:task) { Rake::Task["zeitwerk:validate"] }

      it "passes when every file matches the gem's inflections" do
        File.write("lib/html_utils/parser.rb", "module HTMLUtils; class Parser; end; end\n")

        expect { task.invoke }
          .to output(a_string_including("All files loaded successfully")).to_stdout_from_any_process
      end

      it "fails when a file defines its constant under the default inflection" do
        File.write("lib/html_utils/parser.rb", "module HtmlUtils; class Parser; end; end\n")

        expect { task.invoke }
          .to raise_error(Gempilot::Shell::CommandFailed)
          .and output(a_string_including("parser.rb to define constant HTMLUtils::Parser")).to_stderr_from_any_process
      end
    end

    describe "zeitwerk:all" do
      subject(:task) { Rake::Task["zeitwerk:all"] }

      it "lists constants under the acronym module" do
        expect { task.invoke }
          .to output(row("HTMLUtils::VERSION", "/lib/html_utils/version.rb")).to_stdout_from_any_process
      end
    end
  end

  context "when a dependency also uses Zeitwerk" do
    let(:entry_source) do
      <<~RUBY
        require "zeitwerk"
        require_relative "../dep/other"
        module MyGem
          Zeitwerk::Loader.for_gem.setup
        end
      RUBY
    end

    before do
      mkdir_p("dep/other")
      File.write("dep/other.rb", %(module Other\n  Zeitwerk::Loader.for_gem.setup\nend\n))
      File.write("dep/other/thing.rb", "module Other; class Thing; end; end\n")
    end

    describe "zeitwerk:validate" do
      subject(:task) { Rake::Task["zeitwerk:validate"] }

      it "validates the gem's own files" do
        File.write("lib/my_gem/oops.rb", "module MyGem; class Correct; end; end\n")

        expect { task.invoke }
          .to raise_error(Gempilot::Shell::CommandFailed)
          .and output(a_string_including("oops.rb to define constant MyGem::Oops")).to_stderr_from_any_process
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

  context "when the loader is rooted below lib with push_dir" do
    let(:entry_source) do
      <<~RUBY
        require "zeitwerk"
        module MyGem
          loader = Zeitwerk::Loader.new
          loader.push_dir("\#{__dir__}/my_gem", namespace: MyGem)
          loader.inflector.inflect("version" => "VERSION")
          loader.setup
        end
      RUBY
    end

    describe "zeitwerk:validate" do
      subject(:task) { Rake::Task["zeitwerk:validate"] }

      it "passes" do
        expect { task.invoke }
          .to output(a_string_including("All files loaded successfully")).to_stdout_from_any_process
      end
    end

    describe "zeitwerk:all" do
      subject(:task) { Rake::Task["zeitwerk:all"] }

      it "lists the gem's constants" do
        expect { task.invoke }.to output(row("MyGem::VERSION", "/lib/my_gem/version.rb")).to_stdout_from_any_process
      end
    end
  end

  context "when the gem is an extension (foo-bar in lib/foo/bar.rb)" do
    let(:gem_name) { "foo-bar" }
    let(:require_path) { "foo/bar" }
    let(:module_name) { "Foo::Bar" }
    let(:entry_source) do
      <<~RUBY
        require "zeitwerk"
        module Foo
          module Bar
            Zeitwerk::Loader.for_gem_extension(Foo).setup
          end
        end
      RUBY
    end

    describe "zeitwerk:validate" do
      subject(:task) { Rake::Task["zeitwerk:validate"] }

      it "fails when a file breaks the naming convention" do
        File.write("lib/foo/bar/oops.rb", "module Foo; module Bar; class Correct; end; end; end\n")

        expect { task.invoke }
          .to raise_error(Gempilot::Shell::CommandFailed)
          .and output(a_string_including("oops.rb to define constant Foo::Bar::Oops")).to_stderr_from_any_process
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

  describe "zeitwerk:validate with an unusual root" do
    subject(:task) { Rake::Task["zeitwerk:validate"] }

    context "when root is a relative path containing a quote" do
      let(:root) { "o'brien" }

      it "passes" do
        expect { task.invoke }
          .to output(a_string_including("All files loaded successfully")).to_stdout_from_any_process
      end
    end

    context "when root goes through a symlink" do
      let(:root) do
        File.symlink(".", "link")
        File.join(Dir.pwd, "link")
      end

      it "passes" do
        expect { task.invoke }
          .to output(a_string_including("All files loaded successfully")).to_stdout_from_any_process
      end
    end
  end

  describe "zeitwerk:validate without a usable loader" do
    subject(:task) { Rake::Task["zeitwerk:validate"] }

    context "when the gem does not use Zeitwerk" do
      let(:entry_source) { "module MyGem; end\n" }

      it "fails, naming the lib directory it searched" do
        message = "Zeitwerk: no loader has a root directory under #{File.realpath("lib")}\n"

        expect { task.invoke }
          .to raise_error(Gempilot::Shell::CommandFailed)
          .and output(a_string_including(message)).to_stderr_from_any_process
      end
    end

    context "when the gem's loader was never set up" do
      let(:entry_source) do
        <<~RUBY
          require "zeitwerk"
          module MyGem
            LOADER = Zeitwerk::Loader.for_gem
          end
        RUBY
      end

      it "fails with Zeitwerk's error" do
        expect { task.invoke }
          .to raise_error(Gempilot::Shell::CommandFailed)
          .and output(a_string_including("Zeitwerk::SetupRequired")).to_stderr_from_any_process
      end
    end
  end

  context "when the gem has two loaders under lib" do
    let(:entry_source) do
      <<~RUBY
        require "zeitwerk"
        module MyGem
          Zeitwerk::Loader.for_gem.tap { |loader| loader.ignore("\#{__dir__}/plugins") }.setup
          module Plugins; end
          plugins = Zeitwerk::Loader.new
          plugins.push_dir("\#{__dir__}/plugins", namespace: Plugins)
          plugins.setup
        end
      RUBY
    end

    before do
      mkdir_p("lib/plugins")
      File.write("lib/plugins/greeter.rb", "module MyGem; module Plugins; class Greeter; end; end; end\n")
    end

    describe "zeitwerk:validate" do
      subject(:task) { Rake::Task["zeitwerk:validate"] }

      it "validates the plugin loader's files" do
        File.write("lib/plugins/oops.rb", "module MyGem; module Plugins; class Correct; end; end; end\n")

        expect { task.invoke }
          .to raise_error(Gempilot::Shell::CommandFailed)
          .and output(a_string_including("oops.rb to define constant MyGem::Plugins::Oops")).to_stderr_from_any_process
      end

      it "validates the gem loader's files" do
        File.write("lib/my_gem/oops.rb", "module MyGem; class Correct; end; end\n")

        expect { task.invoke }
          .to raise_error(Gempilot::Shell::CommandFailed)
          .and output(a_string_including("oops.rb to define constant MyGem::Oops")).to_stderr_from_any_process
      end
    end

    describe "zeitwerk:all" do
      subject(:task) { Rake::Task["zeitwerk:all"] }

      it "lists the plugin loader's constants" do
        expect { task.invoke }
          .to output(row("MyGem::Plugins::Greeter", "/lib/plugins/greeter.rb")).to_stdout_from_any_process
      end

      it "lists the gem loader's constants" do
        expect { task.invoke }.to output(row("MyGem::VERSION", "/lib/my_gem/version.rb")).to_stdout_from_any_process
      end
    end
  end
end
