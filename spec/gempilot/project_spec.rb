require "spec_helper"

RSpec.describe Gempilot::Project do
  include FileUtils
  include GemLayout
  include FileHelpers

  subject(:project) { described_class.new(Dir.pwd) }

  def in_tempdir
    Dir.mktmpdir("project_spec") do |tmpdir|
      chdir tmpdir do
        yield tmpdir
      end
    end
  end

  shared_examples "a gem project" do
    describe "#name" do
      it "derives the gem name from the lib layout" do
        expect(project.name).to eq(expected_name)
      end
    end

    describe "#require_path" do
      it "joins the lib segments with slashes" do
        expect(project.require_path).to eq(expected_require_path)
      end
    end

    describe "#module_name" do
      it "reads the constant path that encloses VERSION" do
        expect(project.module_name).to eq(expected_module_name)
      end
    end

    describe "#version" do
      it "does not define the gem's modules in this process" do
        project.version
        expect(Object.const_defined?(expected_module_name.split("::").first)).to be(false)
      end

      it "reads the version value from version.rb" do
        expect(project.version.value).to eq("1.2.3")
      end

      it "points at the version.rb file" do
        expect(project.version.path.to_s).to end_with(version_file)
      end
    end

    describe "#refresh_version!" do
      it "re-reads the version from disk after a file change" do
        project.version
        File.write(version_file, read(version_file).sub("1.2.3", "1.2.4"))
        project.refresh_version!
        expect(project.version.value).to eq("1.2.4")
      end
    end

    describe "#increment_version" do
      it "returns the next patch version" do
        expect(project.increment_version.value).to eq("1.2.4")
      end
    end

    describe "#write_version!" do
      it "replaces the old version string in the file" do
        old_version = project.version
        new_version = project.increment_version
        project.write_version!(old_version, new_version)
        expect(read(version_file)).to include("1.2.4")
      end
    end
  end

  describe "a regular gem" do
    let(:expected_name) { "my_gem" }
    let(:expected_require_path) { "my_gem" }
    let(:expected_module_name) { "MyGem" }
    let(:version_file) { "lib/my_gem/version.rb" }

    around do |example|
      in_tempdir do
        Pathname("lib/my_gem").mkpath
        File.write "lib/my_gem.rb", "module MyGem; end\n"
        File.write version_file, <<~RUBY
          module MyGem
            VERSION = "1.2.3".freeze
          end
        RUBY
        example.run
      end
    end

    it_behaves_like "a gem project"

    context "with a declared project name" do
      subject(:project) { described_class.new(Dir.pwd, name: "my_gem") }

      it_behaves_like "a gem project"
    end

    context "with a root written relative to the working directory" do
      subject(:project) { described_class.new("../#{File.basename(Dir.pwd)}") }

      it_behaves_like "a gem project"
    end

    context "with a root reached through a symlink" do
      subject(:project) { described_class.new(File.join(Dir.pwd, "link")) }

      before { File.symlink(".", "link") }

      it_behaves_like "a gem project"
    end

    context "with a declared project name absent from lib" do
      subject(:project) { described_class.new(Dir.pwd, name: "missing_gem") }

      it "raises a project introspection error naming the missing directory" do
        expect { project.version }
          .to raise_error(Gempilot::Project::ProjectIntrospectionError, %r{lib/missing_gem})
      end
    end

    context "when lib has a .rb file with no matching gem directory" do
      before do
        rm_rf("lib/my_gem")
        rm("lib/my_gem.rb")
        File.write("lib/standalone.rb", "# no matching dir\n")
      end

      it "raises ProjectIntrospectionError" do
        expect { project.name }.to raise_error(Gempilot::Project::ProjectIntrospectionError)
      end
    end

    context "when lib has more than one candidate gem" do
      before { write_rival_gem }

      it "raises ProjectIntrospectionError naming the ambiguity" do
        expect { project.name }
          .to raise_error(Gempilot::Project::ProjectIntrospectionError, /more than one/)
      end
    end

    context "when lib has more than one candidate gem but a declared project name" do
      subject(:project) { described_class.new(Dir.pwd, name: "my_gem") }

      before { write_rival_gem }

      it "resolves the declared gem" do
        expect(project.name).to eq("my_gem")
      end
    end
  end

  describe "a gem extension" do
    let(:expected_name) { "my_gem-extension" }
    let(:expected_require_path) { "my_gem/extension" }
    let(:expected_module_name) { "MyGem::Extension" }
    let(:version_file) { "lib/my_gem/extension/version.rb" }

    around do |example|
      in_tempdir do
        Pathname("lib/my_gem/extension").mkpath
        File.write "lib/my_gem/extension.rb", <<~RUBY
          module MyGem
            module Extension
            end
          end
        RUBY
        File.write version_file, <<~RUBY
          module MyGem
            module Extension
              VERSION = "1.2.3".freeze
            end
          end
        RUBY
        example.run
      end
    end

    it_behaves_like "a gem project"

    context "with a declared project name" do
      subject(:project) { described_class.new(Dir.pwd, name: "my_gem-extension") }

      it_behaves_like "a gem project"
    end
  end

  describe "a gem whose module is an acronym" do
    let(:expected_name) { "html_utils" }
    let(:expected_require_path) { "html_utils" }
    let(:expected_module_name) { "HTMLUtils" }
    let(:version_file) { "lib/html_utils/version.rb" }

    around do |example|
      in_tempdir do
        Pathname("lib/html_utils").mkpath
        File.write "lib/html_utils.rb", "module HTMLUtils; end\n"
        File.write version_file, %(module HTMLUtils\n  VERSION = "1.2.3".freeze\nend\n)
        example.run
      end
    end

    it_behaves_like "a gem project"

    context "when version.rb defines no VERSION constant" do
      before { File.write(version_file, "module HTMLUtils\nend\n") }

      it "raises ProjectIntrospectionError naming the constant" do
        expect { project.version }
          .to raise_error(Gempilot::Project::ProjectIntrospectionError, /VERSION constant/)
      end
    end
  end

  describe "a gem whose version.rb is not a plain nested module" do
    let(:version_file) { "lib/my_gem/version.rb" }
    let(:version_source) { raise NotImplementedError }

    around do |example|
      in_tempdir do
        Pathname("lib/my_gem").mkpath
        File.write "lib/my_gem.rb", "module MyGem; end\n"
        File.write version_file, version_source
        example.run
      end
    end

    context "when it opens the module in compact form under a base it requires" do
      let(:version_source) { %(require_relative "base"\nmodule ProjectSpecBase::Compact\n  VERSION = "1.2.3"\nend\n) }

      before { File.write("lib/my_gem/base.rb", "module ProjectSpecBase; end\n") }

      it "reads the module as written", :aggregate_failures do
        expect(project.module_name).to eq("ProjectSpecBase::Compact")
        expect(project.version_value).to eq("1.2.3")
      end
    end

    context "when it builds the version from constants in a file it requires" do
      let(:version_source) do
        %(require_relative "parts"\nmodule ProjectSpecParts\n  VERSION = [MAJOR, 2, 3].join(".").freeze\nend\n)
      end

      before { File.write("lib/my_gem/parts.rb", %(module ProjectSpecParts\n  MAJOR = "7"\nend\n)) }

      it "reads the computed version" do
        expect(project.version_value).to eq("7.2.3")
      end
    end

    context "when two modules in it define VERSION" do
      let(:version_source) do
        %(module ProjectSpecFirst\n  VERSION = "1.0.0"\nend\nmodule ProjectSpecSecond\n  VERSION = "2.0.0"\nend\n)
      end

      it "takes the first one in the file", :aggregate_failures do
        expect(project.module_name).to eq("ProjectSpecFirst")
        expect(project.version_value).to eq("1.0.0")
      end
    end

    context "when it only defines VERSION if it isn't defined yet" do
      let(:version_source) { %(module ProjectSpecGuarded\n  VERSION = "1.2.3" unless defined?(VERSION)\nend\n) }

      it "still re-reads the version after the file changes" do
        project.version
        File.write(version_file, version_source.sub("1.2.3", "1.2.4"))
        project.refresh_version!
        expect(project.version_value).to eq("1.2.4")
      end
    end

    context "when it calls exit" do
      let(:version_source) { %(module MyGem\n  VERSION = "1.2.3"\nend\nexit\n) }

      it "raises ProjectIntrospectionError instead of ending this process" do
        expect { project.version }.to raise_error(Gempilot::Project::ProjectIntrospectionError, /Could not load/)
      end
    end

    context "when it defines VERSION in a module nested in an anonymous one" do
      let(:version_source) { %(Module.new do\n  module self::Inner\n    VERSION = "1.2.3"\n  end\nend\n) }

      it "raises ProjectIntrospectionError, because the gem's module can't be told" do
        expect { project.module_name }
          .to raise_error(Gempilot::Project::ProjectIntrospectionError, /inside a module/)
      end
    end

    context "when it frozen-string-literals its contents" do
      let(:version_source) { %(# frozen_string_literal: true\n\nmodule ProjectSpecFrozen\n  VERSION = "1.2.3"\nend\n) }

      it "reads the version" do
        expect(project.version_value).to eq("1.2.3")
      end
    end

    context "when VERSION is assigned from outside the module body" do
      let(:version_source) { %(ProjectSpecHolder = Module.new\nProjectSpecHolder::VERSION = "1.2.3"\n) }

      it "raises ProjectIntrospectionError, because the gem's module can't be told" do
        expect { project.module_name }
          .to raise_error(Gempilot::Project::ProjectIntrospectionError, /inside a module/)
      end
    end

    context "when it has a syntax error" do
      let(:version_source) { "module MyGem\n  VERSION = \n" }

      it "raises ProjectIntrospectionError naming the file" do
        message = a_string_including("Could not load", version_file)

        expect { project.version }.to raise_error(Gempilot::Project::ProjectIntrospectionError, message)
      end
    end

    context "when it refers to a constant that does not exist" do
      let(:version_source) { %(module ProjectSpecMissingBase::Thing\n  VERSION = "1.2.3"\nend\n) }

      it "raises ProjectIntrospectionError with the reason" do
        expect { project.version }
          .to raise_error(Gempilot::Project::ProjectIntrospectionError, /ProjectSpecMissingBase/)
      end
    end
  end
end
