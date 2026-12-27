require "spec_helper"

RSpec.describe Gempilot::CLI::Commands::Create do
  describe "author default" do
    context "without any git config" do
      let(:env) do
        {
          "HOME" => "/nonexistent",
          "GIT_CONFIG_NOSYSTEM" => "1",
          "GIT_CONFIG_GLOBAL" => "/nonexistent",
          "BUNDLE_GEMFILE" => Gempilot::ROOT.join("Gemfile").to_s,
          "GEM_HOME" => Gem.default_dir,
          "GEM_PATH" => Gem.path.join(File::PATH_SEPARATOR),
        }
      end

      let(:script) do
        <<~RUBY
          require "bundler/setup"
          require "gempilot"
          require "stringio"
          cmd = Gempilot::CLI::Commands::Create.new(stdout: StringIO.new)
          puts cmd.options[:author].inspect
          puts cmd.options[:email].inspect
        RUBY
      end

      it "is blank instead of crashing", :aggregate_failures do
        result = Gempilot::Shell.capture(RbConfig.ruby, "-e", script, chdir: Dir.pwd, env:)
        expect(result).to be_success
        expect(result.output.lines.first&.strip).to eq('""').or eq("nil")
      end
    end
  end
end
