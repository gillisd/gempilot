require "test_helper"
require "tmpdir"
require "stringio"

module Gempilot
  class CLI
    class NewCommandTest < Minitest::Test
      include FileUtils

      def setup
        @tmpdir = Dir.mktmpdir("new_command_test")
        @original_dir = Dir.pwd

        Dir.chdir(@tmpdir)
        mkdir_p("lib/my_gem")
        File.write("lib/my_gem/version.rb", %(module MyGem\n  VERSION = "0.0.1".freeze\nend\n))
        mkdir_p("test")
        File.write("my_gem.gemspec", 'Gem::Specification.new { |s| s.name = "my_gem" }')
      end

      def teardown
        Dir.chdir(@original_dir)
        rm_rf(@tmpdir)
      end

      # --- Class generation ---

      def test_new_class_creates_lib_file
        run_new_command("class", "MyGem::Authentication")

        assert_path_exists "lib/my_gem/authentication.rb"
      end

      def test_new_class_creates_correct_module_nesting
        run_new_command("class", "MyGem::Authentication")
        content = File.read("lib/my_gem/authentication.rb")

        assert_includes content, "module MyGem"
        assert_includes content, "class Authentication"
      end

      def test_new_class_with_nested_constant_creates_directories
        run_new_command("class", "MyGem::Services::Authentication")

        assert_predicate Pathname("lib/my_gem/services"), :directory?
        assert_path_exists "lib/my_gem/services/authentication.rb"
      end

      def test_new_class_with_nested_constant_has_correct_nesting
        run_new_command("class", "MyGem::Services::Authentication")
        content = File.read("lib/my_gem/services/authentication.rb")

        assert_includes content, "module MyGem"
        assert_includes content, "module Services"
        assert_includes content, "class Authentication"
      end

      def test_new_class_with_deeply_nested_constant
        run_new_command("class", "MyGem::Services::Auth::TokenValidator")
        content = File.read("lib/my_gem/services/auth/token_validator.rb")

        assert_includes content, "module MyGem"
        assert_includes content, "module Services"
        assert_includes content, "module Auth"
        assert_includes content, "class TokenValidator"
      end

      def test_new_class_does_not_create_frozen_string_literal
        run_new_command("class", "MyGem::Authentication")
        content = File.read("lib/my_gem/authentication.rb")

        refute_includes content, "frozen_string_literal"
      end

      def test_new_class_with_constant_notation
        run_new_command("class", "MyGem::SomeNameSpace::NewClass")

        assert_path_exists "lib/my_gem/some_name_space/new_class.rb"
        content = File.read("lib/my_gem/some_name_space/new_class.rb")

        assert_includes content, "module MyGem"
        assert_includes content, "module SomeNameSpace"
        assert_includes content, "class NewClass"
      end

      # --- Test file generation ---

      def test_new_class_creates_minitest_file
        run_new_command("class", "MyGem::Authentication")

        assert_path_exists "test/my_gem/authentication_test.rb"
        content = File.read("test/my_gem/authentication_test.rb")

        assert_includes content, 'require "test_helper"'
        assert_includes content, "module MyGem"
        assert_includes content, "Minitest::Test"
      end

      def test_new_class_creates_rspec_file_when_spec_dir_exists
        rm_rf("test")
        mkdir_p("spec")
        File.write("spec/spec_helper.rb", "")
        run_new_command("class", "MyGem::Authentication")

        assert_path_exists "spec/my_gem/authentication_spec.rb"
        content = File.read("spec/my_gem/authentication_spec.rb")

        assert_includes content, 'require "spec_helper"'
        assert_includes content, "RSpec.describe MyGem::Authentication"
      end

      def test_new_class_creates_nested_test_file
        run_new_command("class", "MyGem::Services::Authentication")

        assert_path_exists "test/my_gem/services/authentication_test.rb"
      end

      # --- Module generation ---

      def test_new_module_creates_lib_file
        run_new_command("module", "MyGem::Middleware")

        assert_path_exists "lib/my_gem/middleware.rb"
        content = File.read("lib/my_gem/middleware.rb")

        assert_includes content, "module MyGem"
        assert_includes content, "module Middleware"
        refute_includes content, "class"
      end

      def test_new_module_does_not_create_test_file
        run_new_command("module", "MyGem::Middleware")

        refute_path_exists "test/my_gem/middleware_test.rb"
      end

      def test_new_module_with_nested_constant
        run_new_command("module", "MyGem::Services::Concerns")
        content = File.read("lib/my_gem/services/concerns.rb")

        assert_includes content, "module MyGem"
        assert_includes content, "module Services"
        assert_includes content, "module Concerns"
      end

      # --- Command generation ---

      def test_new_command_creates_command_file
        mkdir_p("lib/my_gem/cli/commands")
        run_new_command("command", "deploy")

        assert_path_exists "lib/my_gem/cli/commands/deploy.rb"

        content = File.read("lib/my_gem/cli/commands/deploy.rb")

        assert_includes content, "class Deploy < Command"
        assert_includes content, "module MyGem"
        assert_includes content, "module Commands"
        assert_includes content, "description"
      end

      def test_new_command_creates_minitest_file
        mkdir_p("lib/my_gem/cli/commands")
        run_new_command("command", "deploy")

        assert_path_exists "test/my_gem/cli/commands/deploy_test.rb"
        content = File.read("test/my_gem/cli/commands/deploy_test.rb")

        assert_includes content, 'require "test_helper"'
        assert_includes content, "Minitest::Test"
        assert_includes content, "Commands::Deploy"
      end

      def test_new_command_creates_rspec_file_when_spec_dir_exists
        rm_rf("test")
        mkdir_p("spec")
        File.write("spec/spec_helper.rb", "")
        mkdir_p("lib/my_gem/cli/commands")
        run_new_command("command", "deploy")

        assert_path_exists "spec/my_gem/cli/commands/deploy_spec.rb"
        content = File.read("spec/my_gem/cli/commands/deploy_spec.rb")

        assert_includes content, 'require "spec_helper"'
        assert_includes content, "RSpec.describe MyGem::CLI::Commands::Deploy"
      end

      # --- Error handling ---

      def test_new_fails_without_gemspec
        rm("my_gem.gemspec")
        stdout = StringIO.new
        command = Commands::New.new(stdout: stdout)

        exit_code = command.main(["class", "MyGem::Foo"])

        assert_equal 1, exit_code
      end

      def test_new_fails_with_unknown_type
        stdout = StringIO.new
        command = Commands::New.new(stdout: stdout)

        exit_code = command.main(["widget", "MyGem::Foo"])

        assert_equal 1, exit_code
      end

      def test_new_roots_foreign_namespace_under_gem_module
        # Bare or foreign-root constants are auto-prefixed with the gem module
        # rather than rejected; WrongGem::Foo becomes MyGem::WrongGem::Foo.
        run_new_command("class", "WrongGem::Foo")

        assert_path_exists "lib/my_gem/wrong_gem/foo.rb"
      end

      def test_new_class_uses_the_gem_module_as_written_in_version_rb
        write_acronym_gem
        run_new_command("class", "Parser")

        assert_includes File.read("lib/html_utils/parser.rb"), "module HTMLUtils\n"
      end

      def test_new_class_accepts_the_acronym_gem_module_as_root
        write_acronym_gem
        run_new_command("class", "HTMLUtils::Parser")

        assert_path_exists "lib/html_utils/parser.rb"
      end

      def test_new_command_uses_the_gem_module_as_written_in_version_rb
        write_acronym_gem
        run_new_command("command", "deploy")

        assert_includes File.read("lib/html_utils/cli/commands/deploy.rb"), "module HTMLUtils\n"
      end

      # --- Inflection notice, asking the gem's own loader ---

      def test_new_class_names_the_inflection_the_loader_lacks
        write_loader
        output = run_new_command("class", "MyGem::HTMLParser")

        assert_includes output, "expects lib/my_gem/html_parser.rb to define MyGem::HtmlParser"
        assert_includes output, 'loader.inflector.inflect("html_parser" => "HTMLParser")'
      end

      def test_new_class_says_nothing_when_the_loader_already_inflects_the_name
        write_loader('loader.inflector.inflect("html_parser" => "HTMLParser")')
        output = run_new_command("class", "MyGem::HTMLParser")

        refute_includes output, "inflector"
        refute_includes output, "Zeitwerk expects"
        refute_includes output, "Could not"
      end

      def test_new_module_names_the_inflection_a_namespace_lacks
        write_loader('loader.inflector.inflect("client" => "Client")')
        output = run_new_command("module", "MyGem::API::Client")

        assert_includes output, 'loader.inflector.inflect("api" => "API")'
      end

      def test_new_class_says_nothing_for_a_conventional_constant
        write_loader
        output = run_new_command("class", "MyGem::Services::TokenValidator")

        refute_includes output, "inflector"
        refute_includes output, "Zeitwerk expects"
        refute_includes output, "Could not"
      end

      def test_new_class_says_nothing_about_the_gem_module_itself
        write_acronym_gem
        File.write("lib/html_utils.rb", <<~RUBY)
          require "zeitwerk"
          module HTMLUtils
            Zeitwerk::Loader.for_gem.tap { |loader| loader.inflector.inflect("html_utils" => "HTMLUtils") }.setup
          end
        RUBY
        output = run_new_command("class", "Parser")

        refute_includes output, "inflector"
        refute_includes output, "Zeitwerk expects"
        refute_includes output, "Could not"
      end

      def test_new_class_names_only_the_inflections_the_loader_lacks
        write_loader('loader.inflector.inflect("api" => "API")')
        output = run_new_command("class", "MyGem::API::HTMLParser")

        assert_includes output, 'loader.inflector.inflect("html_parser" => "HTMLParser")'
        refute_includes output, '"api" => "API"'
      end

      def test_new_class_ignores_what_the_gem_prints_while_loading
        write_loader('puts "my_gem loaded"')
        output = run_new_command("class", "MyGem::Plain")

        refute_includes output, "Zeitwerk expects"
      end

      def test_new_class_says_nothing_for_a_file_the_loader_ignores
        write_loader(%(loader.ignore("\#{__dir__}/my_gem/html_parser.rb")))
        output = run_new_command("class", "MyGem::HTMLParser")

        refute_includes output, "inflector"
        refute_includes output, "Could not"
        refute_includes output, "Zeitwerk expects"
      end

      def test_new_class_ignores_unterminated_output_from_the_gem
        write_loader('print "loading..."')
        output = run_new_command("class", "MyGem::HTMLParser")

        assert_includes output, "to define MyGem::HtmlParser, not MyGem::HTMLParser"
      end

      def test_new_class_names_the_inflection_too_in_a_collapsed_directory
        mkdir_p("lib/my_gem/concerns")
        write_loader(%(loader.collapse("\#{__dir__}/my_gem/concerns")))
        output = run_new_command("class", "MyGem::Concerns::HTMLThing")

        assert_includes output, "define MyGem::HTMLThing in that file"
        assert_includes output, 'loader.inflector.inflect("html_thing" => "HTMLThing")'
      end

      def test_new_class_says_so_when_the_gem_has_no_zeitwerk_loader
        File.write("lib/my_gem.rb", "module MyGem; end\n")
        output = run_new_command("class", "MyGem::HTMLParser")

        assert_includes output, "Could not ask my_gem's Zeitwerk loader"
      end

      def test_new_class_writes_no_lockfile_into_a_gem_whose_bundle_is_not_installed
        write_loader
        File.write("Gemfile", %(source "https://rubygems.org"\n))
        run_new_command("class", "MyGem::HTMLParser")

        refute_path_exists "Gemfile.lock"
      end

      def test_new_class_says_where_the_loader_wants_a_constant_in_a_collapsed_directory
        mkdir_p("lib/my_gem/concerns")
        write_loader(%(loader.collapse("\#{__dir__}/my_gem/concerns")))
        output = run_new_command("class", "MyGem::Concerns::Thing")

        assert_includes output, "to define MyGem::Thing, not MyGem::Concerns::Thing"
        assert_includes output, "define MyGem::Thing in that file"
      end

      def test_new_class_asks_the_loader_inside_the_gems_bundle
        write_loader
        File.write("Gemfile", %(source "https://rubygems.org"\ngem "gempilot_no_such_gem"\n))
        File.write("Gemfile.lock", <<~LOCK)
          GEM
            remote: https://rubygems.org/
            specs:
              gempilot_no_such_gem (1.0.0)

          PLATFORMS
            ruby

          DEPENDENCIES
            gempilot_no_such_gem
        LOCK
        output = nil
        _out, err = capture_subprocess_io { output = run_new_command("class", "MyGem::HTMLParser") }

        assert_includes output, "Could not ask my_gem's Zeitwerk loader"
        assert_empty err
      end

      # --- Inflection notice, when the gem can't be loaded to ask ---

      def test_new_class_shows_no_backtrace_when_the_gem_cannot_be_loaded
        _out, err = capture_subprocess_io { run_new_command("class", "MyGem::HTMLParser") }

        assert_empty err
      end

      def test_new_class_falls_back_to_the_default_inflector_when_the_gem_cannot_be_loaded
        output = run_new_command("class", "MyGem::HTMLParser")

        assert_includes output, "rake zeitwerk:validate"
        assert_includes output, "Could not ask my_gem's Zeitwerk loader"
        assert_includes output, 'loader.inflector.inflect("html_parser" => "HTMLParser")'
      end

      def test_new_class_says_nothing_for_a_conventional_constant_when_the_gem_cannot_be_loaded
        output = run_new_command("class", "MyGem::Services::TokenValidator")

        refute_includes output, "inflector"
        refute_includes output, "Could not"
      end

      # --- Commands ---

      def test_new_command_keeps_a_constant_name_as_given
        run_new_command("command", "HTMLExport")

        assert_includes File.read("lib/my_gem/cli/commands/html_export.rb"), "class HTMLExport < Command"
      end

      def test_new_command_names_the_inflections_its_file_needs
        output = run_new_command("command", "HTMLExport")

        assert_includes output, 'loader.inflector.inflect("html_export" => "HTMLExport")'
      end

      def test_new_command_refuses_before_writing_anything_without_a_version_file
        rm("lib/my_gem/version.rb")
        stdout = StringIO.new

        exit_code = Commands::New.new(stdout: stdout).main(%w[command deploy])

        assert_equal 1, exit_code
        refute_path_exists "lib/my_gem/cli"
      end

      def test_new_class_refuses_the_gems_own_module
        rm_rf(%w[lib/my_gem my_gem.gemspec])
        mkdir_p("lib/my/gem")
        File.write("my-gem.gemspec", 'Gem::Specification.new { |s| s.name = "my-gem" }')
        File.write("lib/my/gem/version.rb", %(module My\n  module Gem\n    VERSION = "0.0.1".freeze\n  end\nend\n))
        stdout = StringIO.new

        exit_code = Commands::New.new(stdout: stdout).main(%w[class My::Gem])

        assert_equal 1, exit_code
        assert_includes stdout.string, "the gem's own module"
      end

      private

      def write_loader(configuration = nil)
        File.write("lib/my_gem.rb", <<~RUBY)
          require "zeitwerk"
          module MyGem
            Zeitwerk::Loader.for_gem.tap do |loader|
              #{configuration}
              loader.setup
            end
          end
        RUBY
      end

      def write_acronym_gem
        rm_rf(%w[lib/my_gem my_gem.gemspec])
        mkdir_p("lib/html_utils")
        File.write("html_utils.gemspec", 'Gem::Specification.new { |s| s.name = "html_utils" }')
        File.write("lib/html_utils/version.rb", %(module HTMLUtils\n  VERSION = "0.0.1".freeze\nend\n))
      end

      def run_new_command(type, path)
        stdout = StringIO.new
        command = Commands::New.new(stdout: stdout)
        command.main([type, path])
        stdout.string
      end
    end
  end
end
