require "spec_helper"
require "stringio"

RSpec.describe Gempilot::CLI::Commands::New do
  include FileUtils
  include FileHelpers
  include GemLayout

  subject(:command) { described_class.new(stdout: StringIO.new) }

  def use_gem(name)
    modules = { "my_gem" => %w[MyGem], "my-gem" => %w[My Gem] }.fetch(name)
    write_gem(name, *modules, configuration: inflect("cli" => "CLI"))
  end

  def use_rspec
    mkdir_p("spec")
    File.write("spec/spec_helper.rb", "")
  end

  describe "generated helper requires" do
    context "with a minitest gem" do
      before { use_gem("my_gem") }

      it "requires test_helper relatively from a class test" do
        command.main(["class", "MyGem::Authentication"])

        expect(read("test/my_gem/authentication_test.rb")).to include('require_relative "../test_helper"')
      end

      it "requires test_helper relatively from a nested class test" do
        command.main(["class", "MyGem::Services::Authentication"])

        expect(read("test/my_gem/services/authentication_test.rb"))
          .to include('require_relative "../../test_helper"')
      end

      it "requires test_helper relatively from a command test" do
        command.main(["command", "deploy"])

        expect(read("test/my_gem/cli/commands/deploy_test.rb"))
          .to include('require_relative "../../../test_helper"')
      end

      it "leaves the CLI to Zeitwerk in a command test" do
        command.main(["command", "deploy"])

        expect(read("test/my_gem/cli/commands/deploy_test.rb")).not_to include("my_gem/cli\"")
      end
    end

    context "with an rspec gem" do
      before do
        use_gem("my_gem")
        use_rspec
      end

      it "requires spec_helper relatively from a class spec" do
        command.main(["class", "MyGem::Authentication"])

        expect(read("spec/my_gem/authentication_spec.rb")).to include('require_relative "../spec_helper"')
      end

      it "requires spec_helper relatively from a command spec" do
        command.main(["command", "deploy"])

        expect(read("spec/my_gem/cli/commands/deploy_spec.rb"))
          .to include('require_relative "../../../spec_helper"')
      end
    end

    context "with a hyphenated minitest gem" do
      before { use_gem("my-gem") }

      it "requires test_helper relatively from a class test" do
        command.main(["class", "My::Gem::Services::Auth"])

        expect(read("test/my/gem/services/auth_test.rb")).to include('require_relative "../../../test_helper"')
      end

      it "requires test_helper relatively from a command test" do
        command.main(["command", "deploy"])

        expect(read("test/my/gem/cli/commands/deploy_test.rb"))
          .to include('require_relative "../../../../test_helper"')
      end

      it "leaves the CLI to Zeitwerk in a command test" do
        command.main(["command", "deploy"])

        expect(read("test/my/gem/cli/commands/deploy_test.rb")).not_to include("my/gem/cli\"")
      end
    end

    context "with a hyphenated rspec gem" do
      before do
        use_gem("my-gem")
        use_rspec
      end

      it "requires spec_helper relatively from a class spec" do
        command.main(["class", "My::Gem::Services::Auth"])

        expect(read("spec/my/gem/services/auth_spec.rb")).to include('require_relative "../../../spec_helper"')
      end
    end
  end
end
