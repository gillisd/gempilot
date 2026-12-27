require "spec_helper"
require "stringio"

RSpec.describe Gempilot::CLI::Commands::Destroy do
  include FileUtils
  include GemLayout

  subject(:command) { described_class.new(stdout: StringIO.new) }

  before do
    write_gem("my_gem", "MyGem", configuration: inflect("cli" => "CLI"))
    mkdir_p("test")
  end

  def adopt_rspec
    rm_rf("test")
    write_file("spec/spec_helper.rb")
  end

  describe "class destruction" do
    context "with a top-level class" do
      before { write_file("lib/my_gem/authentication.rb", "# placeholder\n") }

      it "removes the class file" do
        command.main(["class", "MyGem::Authentication"])

        expect(File).not_to exist("lib/my_gem/authentication.rb")
      end

      it "removes the test file" do
        write_file("test/my_gem/authentication_test.rb", "# test placeholder\n")
        command.main(["class", "MyGem::Authentication"])

        expect(File).not_to exist("test/my_gem/authentication_test.rb")
      end

      it "removes the class and spec files in an RSpec gem", :aggregate_failures do
        adopt_rspec
        write_file("spec/my_gem/authentication_spec.rb", "# spec")
        command.main(["class", "MyGem::Authentication"])

        expect(File).not_to exist("lib/my_gem/authentication.rb")
        expect(File).not_to exist("spec/my_gem/authentication_spec.rb")
      end
    end

    context "when the class is alone in its namespace" do
      before do
        write_file("lib/my_gem/services/authentication.rb", "# placeholder\n")
        write_file("test/my_gem/services/authentication_test.rb", "# test placeholder\n")
        command.main(["class", "MyGem::Services::Authentication"])
      end

      it "removes the files and their empty parent directories", :aggregate_failures do
        expect(File).not_to exist("lib/my_gem/services/authentication.rb")
        expect(File).not_to be_directory("lib/my_gem/services")
        expect(File).not_to exist("test/my_gem/services/authentication_test.rb")
        expect(File).not_to be_directory("test/my_gem/services")
      end
    end

    context "when the class shares its namespace" do
      before do
        write_file("lib/my_gem/services/authentication.rb", "# placeholder\n")
        write_file("lib/my_gem/services/authorization.rb", "# placeholder\n")
        command.main(["class", "MyGem::Services::Authentication"])
      end

      it "removes only the class file and keeps the directory", :aggregate_failures do
        expect(File).not_to exist("lib/my_gem/services/authentication.rb")
        expect(File).to be_directory("lib/my_gem/services")
        expect(File).to exist("lib/my_gem/services/authorization.rb")
      end
    end

    it "exits 0 when the class file is missing" do
      expect(command.main(["class", "MyGem::NonExistent"])).to eq(0)
    end

    it "exits 0 for a constant from another root" do
      expect(command.main(["class", "WrongGem::Foo"])).to eq(0)
    end

    it "removes a constant from another root under the gem's module" do
      write_file("lib/my_gem/wrong_gem/foo.rb")
      command.main(["class", "WrongGem::Foo"])

      expect(File).not_to exist("lib/my_gem/wrong_gem/foo.rb")
    end
  end

  describe "module destruction" do
    before { write_file("lib/my_gem/middleware.rb", "# placeholder\n") }

    it "removes the module file" do
      command.main(["module", "MyGem::Middleware"])

      expect(File).not_to exist("lib/my_gem/middleware.rb")
    end

    it "leaves the test directory alone" do
      write_file("test/my_gem/something_test.rb", "# test")
      command.main(["module", "MyGem::Middleware"])

      expect(File).to exist("test/my_gem/something_test.rb")
    end
  end

  describe "command destruction" do
    before { write_file("lib/my_gem/cli/commands/deploy.rb", "# command") }

    it "removes the command file" do
      command.main(["command", "deploy"])

      expect(File).not_to exist("lib/my_gem/cli/commands/deploy.rb")
    end

    it "removes the command and test files", :aggregate_failures do
      write_file("test/my_gem/cli/commands/deploy_test.rb", "# test")
      command.main(["command", "deploy"])

      expect(File).not_to exist("lib/my_gem/cli/commands/deploy.rb")
      expect(File).not_to exist("test/my_gem/cli/commands/deploy_test.rb")
    end

    it "removes the command and spec files in an RSpec gem", :aggregate_failures do
      adopt_rspec
      write_file("spec/my_gem/cli/commands/deploy_spec.rb", "# spec")
      command.main(["command", "deploy"])

      expect(File).not_to exist("lib/my_gem/cli/commands/deploy.rb")
      expect(File).not_to exist("spec/my_gem/cli/commands/deploy_spec.rb")
    end
  end

  describe "errors" do
    it "exits 1 without a gemspec" do
      rm("my_gem.gemspec")

      expect(command.main(["class", "MyGem::Foo"])).to eq(1)
    end

    it "exits 1 for an unknown type" do
      expect(command.main(["widget", "MyGem::Foo"])).to eq(1)
    end
  end
end
