module Gempilot
  class CLI
    ## Writes a new gem's files from the same options as +gempilot create+,
    ## without running any commands.
    ##
    ##   Gempilot::CLI::GemScaffold.new.main(["--test", "rspec", "--no-git", "my_gem"])
    ##   # create  my_gem/my_gem.gemspec
    ##   # create  my_gem/Gemfile
    ##   # ...
    class GemScaffold < Command
      using String::Inflectable

      include Generator
      include GemBuilder

      template_dir File.join(Gempilot::ROOT, "data", "templates", "gem")

      option :summary, value: { type: String },
                       desc: "Gem summary"

      option :author, value: {
                        type: String,
                        default: -> { Shell.capture("git", "config", "user.name").output.strip },
                      },
                      desc: "Author name"

      option :email, value: {
                       type: String,
                       default: -> { Shell.capture("git", "config", "user.email").output.strip },
                     },
                     desc: "Author email"

      option :ruby_version, value: {
                              type: String,
                              default: RUBY_VERSION,
                            },
                            desc: "Minimum Ruby version"

      option :test, value: {
                      type: { "minitest" => :minitest, "rspec" => :rspec },
                    },
                    desc: "Test framework"

      option :exe, long: "--[no-]exe", desc: "Create an executable"

      option :git, long: "--[no-]git", desc: "Initialize git repo"

      option :branch, value: { type: String },
                      desc: "Git branch name"

      option :module, value: { type: String, usage: "NAME" },
                      desc: "Module name, when it isn't the camelized gem name (e.g. HTMLUtils)"

      argument :gem_name, required: false,
                          desc: "Name of the gem"

      def run(gem_name = nil)
        puts colors.bold("Creating gem...")
        puts
        collect_options(gem_name)
        print_header
        render_gem
      end

      private

      def collect_options(gem_name)
        collect_gem_name(gem_name)
        derive_naming
        collect_author_info
        collect_summary
        collect_build_options
      end

      def render_gem
        create_directories
        render_core_templates
        render_test_templates
        render_dev_files
        render_config_files
        render_executable
      end

      GEM_NAME_PATTERN = /\A[a-z][a-z0-9]*([_-][a-z0-9]+)*\z/
      private_constant :GEM_NAME_PATTERN

      def collect_gem_name(gem_name)
        @gem_name = gem_name || begin
          puts colors.bright_black("The gem name determines the directory, require path, and gemspec name.")
          ask(colors.green("Gem name"), required: true)
        end
        validate_gem_name
      end

      def validate_gem_name
        return if @gem_name.match?(GEM_NAME_PATTERN)

        puts colors.red("Invalid gem name '#{@gem_name}'.")
        puts colors.red("Use lowercase letters, digits, hyphens, or underscores (e.g., my_gem or my-gem).")
        exit 1
      end

      MODULE_NAME_PATTERN = /\A[A-Z]\w*(::[A-Z]\w*)*\z/
      private_constant :MODULE_NAME_PATTERN

      def derive_naming
        @require_path = @gem_name.tr("-", "/")
        @module_name = options[:module] || @require_path.camelize
        @module_parts = @module_name.split("::")
        validate_module_name
        @base_module = @module_parts.first
        @hyphenated = @gem_name.include?("-")
        @inflections = derive_inflections
      end

      def validate_module_name
        return if @module_name.match?(MODULE_NAME_PATTERN) && @module_parts.size == @require_path.split("/").size

        puts colors.red("Invalid module name '#{@module_name}' for gem '#{@gem_name}'.")
        puts colors.red("Give one constant per segment of the gem name (e.g., #{@require_path.camelize}).")
        exit 1
      end

      # The entry file's name, when Zeitwerk's default inflector would read it as a different constant than the
      # module asks for. The directories above it are the loader's root, so their names are never inflected.
      def derive_inflections
        file = @require_path.split("/").last
        name = @module_parts.last
        Zeitwerk::Inflector.new.camelize(file, nil) == name ? {} : { file => name }
      end

      # The lines that define LOADER from +constructor+, teaching it the gem's inflections first when it has any.
      def loader_lines(constructor)
        return ["LOADER = #{constructor}.tap(&:setup)"] if @inflections.empty?

        pairs = @inflections.map { |file, name| %("#{file}" => "#{name}") }.join(", ")
        ["LOADER = #{constructor}.tap do |loader|", "  loader.inflector.inflect(#{pairs})", "  loader.setup", "end"]
      end

      def collect_author_info
        @author = option_or_ask(:author, "The author name for the gemspec and LICENSE.", "Author name")
        @email = option_or_ask(:email, "The contact email for the gemspec.", "Author email")
      end

      def option_or_ask(key, hint, label)
        options[key].then { |v| v.to_s.empty? ? nil : v } || begin
          puts colors.bright_black(hint)
          ask(colors.green(label), required: true)
        end
      end

      def collect_summary
        @summary = options[:summary] || begin
          puts
          puts colors.bright_black("A short (one line) summary of what your gem does.")
          ask(colors.green("Summary"), default: "A new Ruby gem")
        end
        @ruby_version = options[:ruby_version]
      end

      def collect_build_options
        collect_test_framework
        collect_exe_option
        collect_git_options
      end

      def collect_test_framework
        @test_framework = options[:test] || begin
          puts
          puts colors.bright_black("Choose a test framework for your gem:")
          puts "  * #{colors.bold("Minitest")} - https://github.com/minitest/minitest"
          puts "  * #{colors.bold("RSpec")}    - https://rspec.info"
          ask_multiple_choice(colors.green("Test framework"), { "minitest" => :minitest, "rspec" => :rspec })
        end
      end

      def collect_exe_option
        return if options.key?(:exe)

        puts
        puts colors.bright_black("An executable in exe/ lets users run your gem from the command line.")
        prompt = colors.green("Create an executable")
        options[:exe] = ask_yes_or_no(prompt, default: false)
      end

      def collect_git_options
        collect_git_flag
        collect_branch if options[:git]
      end

      def collect_git_flag
        return if options.key?(:git)

        puts
        puts colors.bright_black("Initialize a git repository with an initial commit.")
        prompt = colors.green("Initialize git repo")
        options[:git] = ask_yes_or_no(prompt, default: true)
      end

      def collect_branch
        @branch = options[:branch] || begin
          puts
          puts colors.bright_black("The default branch name for the new git repository.")
          ask(colors.green("Branch name"), default: "master")
        end
      end

      def print_header
        styled_name = colors.bold(colors.cyan(@gem_name))
        puts
        puts colors.bright_white("Creating gem '") + styled_name + colors.bright_white("'...")
        puts
      end

      def minor_version_for(version)
        version.split(".")[0..1].join(".")
      end
    end
  end
end
