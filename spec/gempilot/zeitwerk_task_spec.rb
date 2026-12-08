require "spec_helper"

RSpec.describe Gempilot::ZeitwerkTask do
  include RakeSandbox

  let(:gem_name) { "my_gem" }
  let(:module_name) { "MyGem" }
  let(:loader_definition) { "Zeitwerk::Loader.for_gem.tap(&:setup)" }

  def write_gem
    FileUtils.mkdir_p("lib/#{gem_name}")
    File.write("#{gem_name}.gemspec", %(Gem::Specification.new { |s| s.name = "#{gem_name}" }))
    File.write("lib/#{gem_name}.rb", <<~RUBY)
      require "zeitwerk"
      module #{module_name}
        LOADER = #{loader_definition}
      end
    RUBY
    File.write("lib/#{gem_name}/version.rb", <<~RUBY)
      module #{module_name}
        VERSION = "1.0.0".freeze
      end
    RUBY
  end

  before do
    write_gem
    described_class.new(root: Dir.pwd)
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

      it "fails" do
        expect { task.invoke }.to raise_error(Gempilot::Shell::CommandFailed)
      end
    end
  end

  describe "zeitwerk:all" do
    subject(:task) { Rake::Task["zeitwerk:all"] }

    it "runs for a conventionally-named gem" do
      expect { task.invoke }.not_to raise_error
    end
  end

  context "when the gem's module is an acronym (HTMLUtils in html_utils.rb)" do
    let(:gem_name) { "html_utils" }
    let(:module_name) { "HTMLUtils" }
    let(:loader_definition) do
      <<~RUBY.chomp
        Zeitwerk::Loader.for_gem.tap do |loader|
            loader.inflector.inflect("html_utils" => "HTMLUtils")
            loader.setup
          end
      RUBY
    end

    describe "zeitwerk:validate" do
      subject(:task) { Rake::Task["zeitwerk:validate"] }

      it "passes when every file matches the gem's inflections" do
        File.write("lib/html_utils/parser.rb", "module HTMLUtils; class Parser; end; end\n")

        expect { task.invoke }.not_to raise_error
      end

      it "reports success" do
        expect { task.invoke }
          .to output(a_string_including("All files loaded successfully")).to_stdout_from_any_process
      end

      it "fails when a file defines its constant under the default inflection" do
        File.write("lib/html_utils/parser.rb", "module HtmlUtils; class Parser; end; end\n")

        expect { task.invoke }.to raise_error(Gempilot::Shell::CommandFailed)
      end
    end

    describe "zeitwerk:all" do
      subject(:task) { Rake::Task["zeitwerk:all"] }

      it "lists constants under the acronym module" do
        expect { task.invoke }
          .to output(/HTMLUtils::VERSION/).to_stdout_from_any_process
      end
    end
  end
end
