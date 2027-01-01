require "spec_helper"

# Loads each fixture gem in a child Ruby and asks its Zeitwerk loader.
RSpec.describe Gempilot::Project, :tmpdir do
  include FileUtils
  include GemLayout
  include FileHelpers

  subject(:project) { described_class.new(Dir.pwd) }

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
      it "is the constant the gem's loader expects for the gem's directory" do
        expect(project.module_name).to eq(expected_module_name)
      end

      it "does not define the gem's modules in this process" do
        project.module_name
        expect(Object.const_defined?(expected_module_name.split("::").first)).to be(false)
      end
    end

    describe "#version" do
      it "reads the version value the loaded gem reports" do
        expect(project.version.value).to eq("1.2.3")
      end

      it "points at the version.rb file" do
        expect(project.version.path.to_s).to end_with(version_file)
      end
    end

    describe "#refresh_version!" do
      it "re-reads the version after a file change" do
        project.version
        write_file(version_file, read(version_file).sub("1.2.3", "1.2.4"))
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

    before { write_gem("my_gem", "MyGem", version: "1.2.3") }

    it_behaves_like "a gem project"

    context "with a declared project name" do
      subject(:project) { described_class.new(Dir.pwd, name: "my_gem") }

      it_behaves_like "a gem project"
    end

    describe "#lockfile" do
      it "is the gem's Gemfile.lock" do
        write_file("Gemfile.lock", "")
        expect(project.lockfile).to eq(Pathname.pwd / "Gemfile.lock")
      end

      it "is nil when the gem has none" do
        expect(project.lockfile).to be_nil
      end
    end

    describe "#versioning" do
      it "acts on the current version" do
        expect(project.versioning.version).to eq(project.version)
      end

      it "takes the gem's Gemfile.lock along" do
        write_file("Gemfile.lock", "")
        expect(project.versioning.lockfile).to eq(project.lockfile)
      end
    end

    context "with a root written relative to the working directory" do
      subject(:project) { described_class.new(Pathname("..").join(Pathname.pwd.basename)) }

      it "names the gem's module" do
        expect(project.module_name).to eq("MyGem")
      end
    end

    context "with a root reached through a symlink" do
      subject(:project) { described_class.new(Pathname.pwd.join("link")) }

      before { Pathname("link").make_symlink(".") }

      it "names the gem's module" do
        expect(project.module_name).to eq("MyGem")
      end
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
        write_file("lib/standalone.rb", "# no matching dir\n")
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

    before { write_gem("my_gem-extension", "MyGem", "Extension", version: "1.2.3") }

    it_behaves_like "a gem project"

    context "with a declared project name" do
      subject(:project) { described_class.new(Dir.pwd, name: "my_gem-extension") }

      it_behaves_like "a gem project"
    end
  end

  describe "a gem whose loader inflects its module (HTMLUtils in html_utils)" do
    let(:expected_name) { "html_utils" }
    let(:expected_require_path) { "html_utils" }
    let(:expected_module_name) { "HTMLUtils" }
    let(:version_file) { "lib/html_utils/version.rb" }

    before do
      write_gem("html_utils", "HTMLUtils", version: "1.2.3", configuration: inflect("html_utils" => "HTMLUtils"))
    end

    it_behaves_like "a gem project"
  end

  describe "a gem with a plain loader, which does not read version.rb as VERSION" do
    let(:expected_name) { "my_gem" }
    let(:expected_require_path) { "my_gem" }
    let(:expected_module_name) { "MyGem" }
    let(:version_file) { "lib/my_gem/version.rb" }
    let(:plain_loader_entry) do
      <<~RUBY
        require "zeitwerk"
        loader = Zeitwerk::Loader.new
        loader.push_dir(__dir__)
        loader.ignore("\#{__dir__}/my_gem/version.rb")
        loader.setup
        module MyGem; end
      RUBY
    end

    before { write_gem("my_gem", "MyGem", version: "1.2.3", entry: plain_loader_entry) }

    it_behaves_like "a gem project"
  end

  describe "a gem whose loader can't be asked" do
    before { write_gem("my_gem", "MyGem") }

    def introspection_error(message)
      raise_error(Gempilot::Project::ProjectIntrospectionError, a_string_including(message))
    end

    context "when the gem has no Zeitwerk loader" do
      before { write_entry_file("my_gem", loaderless_entry("MyGem")) }

      it "raises ProjectIntrospectionError saying so" do
        expect {
          project.module_name
        }.to introspection_error("lib/my_gem.rb did not load, or set up no Zeitwerk loader")
      end
    end

    context "when the gem fails to load" do
      before { write_entry_file("my_gem", GemLayout::BROKEN_ENTRY) }

      it "raises ProjectIntrospectionError" do
        expect { project.version }
          .to introspection_error("lib/my_gem.rb did not load")
          .and output(/broken entry file/).to_stderr_from_any_process
      end
    end

    context "when the gem's module defines no VERSION" do
      before { write_file("lib/my_gem/version.rb", "module MyGem\n  module Version; end\nend\n") }

      it "raises ProjectIntrospectionError with Zeitwerk's reason" do
        expect { project.version }.to introspection_error("version.rb to define constant MyGem::VERSION")
      end

      it "still knows the gem's module" do
        expect(project.module_name).to eq("MyGem")
      end
    end

    context "when the gem has no version file" do
      before { rm("lib/my_gem/version.rb") }

      it "raises ProjectIntrospectionError naming the file" do
        expect { project.version }.to introspection_error("lib/my_gem/version.rb")
      end

      it "still knows the gem's module" do
        expect(project.module_name).to eq("MyGem")
      end
    end

    context "when the gem's VERSION is an object that only prints like a version" do
      before { write_file("lib/my_gem/version.rb", %(module MyGem\n  VERSION = Gem::Version.new("1.2.3")\nend\n)) }

      it "still knows the gem's module, which does not depend on the version" do
        expect(project.module_name).to eq("MyGem")
      end

      it "raises ProjectIntrospectionError naming its class" do
        expect { project.version }.to introspection_error("MyGem::VERSION as a String, not Gem::Version")
      end
    end

    context "when the gem's VERSION is not a String" do
      before { write_file("lib/my_gem/version.rb", "module MyGem\n  VERSION = [1, 2, 3].freeze\nend\n") }

      it "raises ProjectIntrospectionError naming the constant" do
        expect { project.version }.to introspection_error("MyGem::VERSION as a String, not Array")
      end
    end
  end
end
