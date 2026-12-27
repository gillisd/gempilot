require "spec_helper"
require "stringio"

RSpec.describe Gempilot::CLI::Commands::New do
  include FileUtils
  include GemLayout
  include FileHelpers

  subject(:command) { described_class.new(stdout: StringIO.new) }

  before do
    mkdir_p("test")
    write_gem("my_gem", "MyGem", configuration: inflect("cli" => "CLI"))
  end

  def use_rspec
    rm_rf("test")
    write_file("spec/spec_helper.rb")
  end

  describe "class" do
    it "creates the lib file" do
      command.main(["class", "MyGem::Authentication"])

      expect(File).to exist("lib/my_gem/authentication.rb")
    end

    it "nests the class in the gem module" do
      command.main(["class", "MyGem::Authentication"])

      expect(read("lib/my_gem/authentication.rb")).to include("module MyGem", "class Authentication")
    end

    it "leaves out the frozen_string_literal comment" do
      command.main(["class", "MyGem::Authentication"])

      expect(read("lib/my_gem/authentication.rb")).not_to include("frozen_string_literal")
    end

    it "creates a directory for a namespace", :aggregate_failures do
      command.main(["class", "MyGem::Services::Authentication"])

      expect(File).to be_directory("lib/my_gem/services")
      expect(File).to exist("lib/my_gem/services/authentication.rb")
    end

    it "nests the class in its namespace" do
      command.main(["class", "MyGem::Services::Authentication"])

      expect(read("lib/my_gem/services/authentication.rb"))
        .to include("module MyGem", "module Services", "class Authentication")
    end

    it "nests the class in every level of a deep namespace" do
      command.main(["class", "MyGem::Services::Auth::TokenValidator"])

      expect(read("lib/my_gem/services/auth/token_validator.rb"))
        .to include("module MyGem", "module Services", "module Auth", "class TokenValidator")
    end

    it "underscores multi-word constants in the path", :aggregate_failures do
      command.main(["class", "MyGem::SomeNameSpace::NewClass"])

      expect(File).to exist("lib/my_gem/some_name_space/new_class.rb")
      expect(read("lib/my_gem/some_name_space/new_class.rb"))
        .to include("module MyGem", "module SomeNameSpace", "class NewClass")
    end

    it "roots a foreign namespace under the gem module" do
      command.main(["class", "WrongGem::Foo"])

      expect(File).to exist("lib/my_gem/wrong_gem/foo.rb")
    end

    context "with a Minitest gem" do
      it "creates a Minitest test", :aggregate_failures do
        command.main(["class", "MyGem::Authentication"])

        expect(File).to exist("test/my_gem/authentication_test.rb")
        expect(read("test/my_gem/authentication_test.rb")).to include("module MyGem", "Minitest::Test")
      end

      it "creates a namespaced class's test in the namespace's directory" do
        command.main(["class", "MyGem::Services::Authentication"])

        expect(File).to exist("test/my_gem/services/authentication_test.rb")
      end
    end

    context "with an RSpec gem" do
      before { use_rspec }

      it "creates a spec", :aggregate_failures do
        command.main(["class", "MyGem::Authentication"])

        expect(File).to exist("spec/my_gem/authentication_spec.rb")
        expect(read("spec/my_gem/authentication_spec.rb")).to include("RSpec.describe MyGem::Authentication")
      end
    end
  end

  describe "module" do
    it "creates the lib file, with no class in it", :aggregate_failures do
      command.main(["module", "MyGem::Middleware"])

      expect(File).to exist("lib/my_gem/middleware.rb")
      expect(read("lib/my_gem/middleware.rb")).to include("module MyGem", "module Middleware")
      expect(read("lib/my_gem/middleware.rb")).not_to include("class")
    end

    it "creates no test file" do
      command.main(["module", "MyGem::Middleware"])

      expect(File).not_to exist("test/my_gem/middleware_test.rb")
    end

    it "nests the module in its namespace" do
      command.main(["module", "MyGem::Services::Concerns"])

      expect(read("lib/my_gem/services/concerns.rb"))
        .to include("module MyGem", "module Services", "module Concerns")
    end
  end

  describe "command" do
    before { mkdir_p("lib/my_gem/cli/commands") }

    it "creates the command file", :aggregate_failures do
      command.main(["command", "deploy"])

      expect(File).to exist("lib/my_gem/cli/commands/deploy.rb")
      expect(read("lib/my_gem/cli/commands/deploy.rb"))
        .to include("class Deploy < Command", "module MyGem", "module Commands", "description")
    end

    context "with a Minitest gem" do
      it "creates a Minitest test", :aggregate_failures do
        command.main(["command", "deploy"])

        expect(File).to exist("test/my_gem/cli/commands/deploy_test.rb")
        expect(read("test/my_gem/cli/commands/deploy_test.rb")).to include("Minitest::Test", "Commands::Deploy")
      end
    end

    context "with an RSpec gem" do
      before { use_rspec }

      it "creates a spec", :aggregate_failures do
        command.main(["command", "deploy"])

        expect(File).to exist("spec/my_gem/cli/commands/deploy_spec.rb")
        expect(read("spec/my_gem/cli/commands/deploy_spec.rb"))
          .to include("RSpec.describe MyGem::CLI::Commands::Deploy")
      end
    end
  end

  describe "errors" do
    it "fails without a gemspec" do
      rm("my_gem.gemspec")

      expect(command.main(["class", "MyGem::Foo"])).to eq(1)
    end

    it "fails for an unknown type" do
      expect(command.main(["widget", "MyGem::Foo"])).to eq(1)
    end

    it "writes nothing for an unknown type" do
      expect { command.main(["widget", "MyGem::Foo"]) }.not_to(change { Dir.glob("**/*") })
    end
  end
end
