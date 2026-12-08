require "test_helper"
require "tmpdir"
require "stringio"

module Gempilot
  class CLI
    class DestroyCommandTest < Minitest::Test
      include FileUtils

      def setup
        @tmpdir = Dir.mktmpdir("destroy_command_test")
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

      # --- Class destruction ---

      def test_destroy_class_removes_lib_file
        create_class_file("lib/my_gem/authentication.rb")
        run_destroy_command("class", "MyGem::Authentication")

        refute_path_exists "lib/my_gem/authentication.rb"
      end

      def test_destroy_class_removes_test_file
        create_class_file("lib/my_gem/authentication.rb")
        create_test_file("test/my_gem/authentication_test.rb")
        run_destroy_command("class", "MyGem::Authentication")

        refute_path_exists "test/my_gem/authentication_test.rb"
      end

      def test_destroy_class_removes_empty_parent_dirs
        mkdir_p("lib/my_gem/services")
        create_class_file("lib/my_gem/services/authentication.rb")
        mkdir_p("test/my_gem/services")
        create_test_file("test/my_gem/services/authentication_test.rb")

        run_destroy_command("class", "MyGem::Services::Authentication")

        refute_path_exists "lib/my_gem/services/authentication.rb"
        refute_predicate Pathname("lib/my_gem/services"), :directory?,
                         "Empty parent directory lib/my_gem/services should be removed"
        refute_path_exists "test/my_gem/services/authentication_test.rb"
        refute_predicate Pathname("test/my_gem/services"), :directory?,
                         "Empty parent directory test/my_gem/services should be removed"
      end

      def test_destroy_class_preserves_non_empty_parent_dirs
        mkdir_p("lib/my_gem/services")
        create_class_file("lib/my_gem/services/authentication.rb")
        create_class_file("lib/my_gem/services/authorization.rb")

        run_destroy_command("class", "MyGem::Services::Authentication")

        refute_path_exists "lib/my_gem/services/authentication.rb"
        assert_predicate Pathname("lib/my_gem/services"), :directory?,
                         "Non-empty parent directory should be preserved"
        assert_path_exists "lib/my_gem/services/authorization.rb"
      end

      def test_destroy_class_skips_missing_file
        stdout = StringIO.new
        command = Commands::Destroy.new(stdout: stdout)
        exit_code = command.main(["class", "MyGem::NonExistent"])

        assert_equal 0, exit_code
      end

      def test_destroy_class_removes_rspec_spec_file
        rm_rf("test")
        mkdir_p("spec/my_gem")
        File.write("spec/spec_helper.rb", "")
        create_class_file("lib/my_gem/authentication.rb")
        File.write("spec/my_gem/authentication_spec.rb", "# spec")

        run_destroy_command("class", "MyGem::Authentication")

        refute_path_exists "lib/my_gem/authentication.rb"
        refute_path_exists "spec/my_gem/authentication_spec.rb"
      end

      # --- Module destruction ---

      def test_destroy_module_removes_lib_file
        create_class_file("lib/my_gem/middleware.rb")
        run_destroy_command("module", "MyGem::Middleware")

        refute_path_exists "lib/my_gem/middleware.rb"
      end

      def test_destroy_module_does_not_touch_test_dir
        create_class_file("lib/my_gem/middleware.rb")
        mkdir_p("test/my_gem")
        File.write("test/my_gem/something_test.rb", "# test")

        run_destroy_command("module", "MyGem::Middleware")

        assert_path_exists "test/my_gem/something_test.rb"
      end

      # --- Command destruction ---

      def test_destroy_command_removes_command_file
        mkdir_p("lib/my_gem/cli/commands")
        File.write("lib/my_gem/cli/commands/deploy.rb", "# command")

        run_destroy_command("command", "deploy")

        refute_path_exists "lib/my_gem/cli/commands/deploy.rb"
      end

      def test_destroy_command_removes_test_file
        mkdir_p("lib/my_gem/cli/commands")
        File.write("lib/my_gem/cli/commands/deploy.rb", "# command")
        mkdir_p("test/my_gem/cli/commands")
        File.write("test/my_gem/cli/commands/deploy_test.rb", "# test")

        run_destroy_command("command", "deploy")

        refute_path_exists "lib/my_gem/cli/commands/deploy.rb"
        refute_path_exists "test/my_gem/cli/commands/deploy_test.rb"
      end

      def test_destroy_command_removes_rspec_test_file
        rm_rf("test")
        mkdir_p("spec")
        File.write("spec/spec_helper.rb", "")
        mkdir_p("lib/my_gem/cli/commands")
        File.write("lib/my_gem/cli/commands/deploy.rb", "# command")
        mkdir_p("spec/my_gem/cli/commands")
        File.write("spec/my_gem/cli/commands/deploy_spec.rb", "# spec")

        run_destroy_command("command", "deploy")

        refute_path_exists "lib/my_gem/cli/commands/deploy.rb"
        refute_path_exists "spec/my_gem/cli/commands/deploy_spec.rb"
      end

      # --- Error handling ---

      def test_destroy_fails_without_gemspec
        rm("my_gem.gemspec")
        stdout = StringIO.new
        command = Commands::Destroy.new(stdout: stdout)

        exit_code = command.main(["class", "MyGem::Foo"])

        assert_equal 1, exit_code
      end

      def test_destroy_fails_with_unknown_type
        stdout = StringIO.new
        command = Commands::Destroy.new(stdout: stdout)

        exit_code = command.main(["widget", "MyGem::Foo"])

        assert_equal 1, exit_code
      end

      def test_destroy_roots_foreign_namespace_under_gem_module
        # Bare or foreign-root constants are auto-prefixed with the gem module
        # rather than rejected; WrongGem::Foo becomes MyGem::WrongGem::Foo.
        stdout = StringIO.new
        command = Commands::Destroy.new(stdout: stdout)

        exit_code = command.main(["class", "WrongGem::Foo"])

        assert_equal 0, exit_code
      end

      def test_destroy_class_finds_a_bare_constant_in_an_acronym_gem
        write_acronym_gem
        create_class_file("lib/html_utils/parser.rb")
        run_destroy_command("class", "Parser")

        refute_path_exists "lib/html_utils/parser.rb"
      end

      def test_destroy_class_refuses_to_guess_the_module_without_a_version_file
        rm("lib/my_gem/version.rb")
        stdout = StringIO.new

        exit_code = Commands::Destroy.new(stdout: stdout).main(%w[class Widget])

        assert_equal 1, exit_code
        assert_includes stdout.string, "lib/my_gem/version.rb"
      end

      def test_destroy_command_needs_no_version_file
        rm("lib/my_gem/version.rb")
        stdout = StringIO.new

        exit_code = Commands::Destroy.new(stdout: stdout).main(%w[command deploy])

        assert_equal 0, exit_code
      end

      def test_destroy_class_finds_a_constant_under_a_module_that_does_not_underscore_to_its_path
        rm_rf(%w[lib/my_gem my_gem.gemspec])
        mkdir_p("lib/oauth2")
        File.write("oauth2.gemspec", 'Gem::Specification.new { |s| s.name = "oauth2" }')
        File.write("lib/oauth2/version.rb", %(module OAuth2\n  VERSION = "0.0.1".freeze\nend\n))
        create_class_file("lib/oauth2/token.rb")
        run_destroy_command("class", "OAuth2::Token")

        refute_path_exists "lib/oauth2/token.rb"
      end

      def test_destroy_module_refuses_the_gems_own_module
        rm_rf(%w[lib/my_gem my_gem.gemspec])
        mkdir_p("lib/my/gem")
        File.write("my-gem.gemspec", 'Gem::Specification.new { |s| s.name = "my-gem" }')
        File.write("lib/my/gem/version.rb", %(module My\n  module Gem\n    VERSION = "0.0.1".freeze\n  end\nend\n))
        File.write("lib/my/gem.rb", "# entry\n")
        stdout = StringIO.new

        exit_code = Commands::Destroy.new(stdout: stdout).main(%w[module My::Gem])

        assert_equal 1, exit_code
        assert_path_exists "lib/my/gem.rb"
      end

      private

      def write_acronym_gem
        rm_rf(%w[lib/my_gem my_gem.gemspec])
        mkdir_p("lib/html_utils")
        File.write("html_utils.gemspec", 'Gem::Specification.new { |s| s.name = "html_utils" }')
        File.write("lib/html_utils/version.rb", %(module HTMLUtils\n  VERSION = "0.0.1".freeze\nend\n))
      end

      def run_destroy_command(type, path)
        stdout = StringIO.new
        command = Commands::Destroy.new(stdout: stdout)
        command.main([type, path])
      end

      def create_class_file(path)
        mkdir_p(File.dirname(path))
        File.write(path, "# placeholder\n")
      end

      def create_test_file(path)
        mkdir_p(File.dirname(path))
        File.write(path, "# test placeholder\n")
      end
    end
  end
end
