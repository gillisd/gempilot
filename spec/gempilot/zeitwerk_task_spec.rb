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

    context "when a misnamed file sits in a directory the loader does not eager load" do
      let(:entry_options) { { configuration: %(loader.do_not_eager_load("\#{__dir__}/my_gem/lazy")) } }

      before { write_file("lib/my_gem/lazy/oops.rb", "module MyGem; module Lazy; class Correct; end; end; end\n") }

      it "still validates it" do
        expect { task.invoke }.to fail_expecting("MyGem::Lazy::Oops")
      end
    end

    context "when the gem reads ARGV while loading" do
      let(:entry_options) { { before: %(abort "ARGV is not empty: \#{ARGV.inspect}" unless ARGV.empty?) } }

      it "sees no arguments" do
        expect { task.invoke }.to all_files_loaded
      end
    end

    context "when another loader's root directory no longer exists" do
      let(:entry_options) do
        { before: <<~RUBY }
          require "tmpdir"
          gone = Dir.mktmpdir
          Zeitwerk::Loader.new.tap { |loader| loader.push_dir(gone) }.setup
          Dir.rmdir(gone)
        RUBY
      end

      it "passes" do
        expect { task.invoke }.to all_files_loaded
      end
    end

    context "when the gem replaced a loader it had unregistered" do
      let(:entry_options) { { before: "Zeitwerk::Loader.for_gem.tap(&:setup).tap(&:unload).unregister" } }

      it "validates the registered loader only" do
        expect { task.invoke }.to all_files_loaded
      end
    end

    context "when a sibling directory's name starts with lib" do
      let(:entry_options) do
        { before: <<~RUBY }
          module Extra; end
          extra = Zeitwerk::Loader.new
          extra.push_dir("\#{__dir__}/../lib_extra", namespace: Extra)
          extra.setup
        RUBY
      end

      before { write_file("lib_extra/oops.rb", "module Extra; class Correct; end; end\n") }

      it "leaves that directory's loader alone" do
        expect { task.invoke }.to all_files_loaded
      end
    end

    context "when the gem's loader also has a root outside lib" do
      let(:entry_options) { { configuration: %(loader.push_dir("\#{__dir__}/../extra")) } }

      before do
        mkdir_p("extra")
        write_file("lib/my_gem/oops.rb", "module MyGem; class Correct; end; end\n")
      end

      it "still validates the gem" do
        expect { task.invoke }.to fail_expecting("MyGem::Oops")
      end
    end

    context "when root is a relative path containing a quote" do
      let(:root) { "o'brien" }

      it "passes" do
        expect { task.invoke }.to all_files_loaded
      end
    end

    context "when root goes through a symlink" do
      let(:root) do
        Pathname("link").make_symlink(".")
        Pathname.pwd.join("link")
      end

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

    context "when the gem's loader was never set up" do
      let(:entry_source) { %(require "zeitwerk"\nmodule MyGem\n  LOADER = Zeitwerk::Loader.for_gem\nend\n) }

      it "fails with Zeitwerk's error" do
        expect { task.invoke }
          .to raise_error(Gempilot::Shell::CommandFailed)
          .and output(a_string_including("Zeitwerk::SetupRequired")).to_stderr_from_any_process
      end
    end
  end

  describe "zeitwerk:all" do
    subject(:task) { Rake::Task["zeitwerk:all"] }

    it "lists each constant with its file" do
      expect { task.invoke }.to output(row("MyGem::VERSION", "/lib/my_gem/version.rb")).to_stdout_from_any_process
    end

    it "sorts the rows by constant" do
      %w[Zeta Alpha Mid].each { write_file("lib/my_gem/#{it.downcase}.rb", "module MyGem; class #{it}; end; end\n") }
      sorted = satisfy("be sorted by constant") { |out| out.scan(/MyGem::\w+/).then { it == it.sort } }

      expect { task.invoke }.to output(sorted).to_stdout_from_any_process
    end

    context "when the gem replaced a loader it had unregistered" do
      let(:entry_options) { { before: "Zeitwerk::Loader.for_gem.tap(&:setup).tap(&:unload).unregister" } }

      it "lists each constant once" do
        once = satisfy("list VERSION once") { |out| out.scan("MyGem::VERSION").one? }

        expect { task.invoke }.to output(once).to_stdout_from_any_process
      end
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
      write_file("dep/other.rb", %(module Other\n  Zeitwerk::Loader.for_gem.setup\nend\n))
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
        expect { task.invoke }.to all_files_loaded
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

    before { write_file("lib/plugins/greeter.rb", "module MyGem; module Plugins; class Greeter; end; end; end\n") }

    describe "zeitwerk:validate" do
      subject(:task) { Rake::Task["zeitwerk:validate"] }

      it "validates the plugin loader's files" do
        write_file("lib/plugins/oops.rb", "module MyGem; module Plugins; class Correct; end; end; end\n")

        expect { task.invoke }.to fail_expecting("MyGem::Plugins::Oops")
      end

      it "validates the gem loader's files" do
        write_file("lib/my_gem/oops.rb", "module MyGem; class Correct; end; end\n")

        expect { task.invoke }.to fail_expecting("MyGem::Oops")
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
