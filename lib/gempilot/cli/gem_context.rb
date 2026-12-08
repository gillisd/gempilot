module Gempilot
  class CLI
    ## Shared context for commands that operate inside an existing gem.
    module GemContext
      private

      def detect_gem_context
        gemspec = Dir.glob("*.gemspec").first

        unless gemspec
          puts colors.red("No gemspec found in current directory. Run this from your gem's root.")
          exit 1
        end

        @gem_name = File.basename(gemspec, ".gemspec")
        @require_path = @gem_name.tr("-", "/")
        @test_framework = detect_test_framework
      end

      # The gem's module as its own Zeitwerk loader names it. Nothing else says how the module is written, so
      # a gem that can't be loaded can't have classes, modules or commands generated in it.
      def gem_module
        @gem_module ||= begin
          project.module_name
        rescue Project::ProjectIntrospectionError => e
          refuse(e.message)
        end
      end

      def refuse(message)
        puts colors.red(message)
        exit 1
      end

      # Detect rspec by its canonical config files rather than the mere
      # presence of a spec/ directory, which a minitest project may also have.
      def detect_test_framework
        return :rspec if File.exist?(".rspec") || File.exist?(File.join("spec", "spec_helper.rb"))

        :minitest
      end

      def project
        @project ||= Project.new(Dir.pwd, name: @gem_name)
      end

      def gem_constant(input)
        constant = GemConstant.new(input: input, gem_module: gem_module, require_path: @require_path)
        refuse("#{input} is not a constant name.") unless constant.valid?
        refuse("#{input} is the gem's own module; its file is the gem's entry point.") if constant.own_parts.empty?

        constant
      end

      # A command's constant, named the way CommandKit's auto-loader will look it up from its file name.
      def command_constant(name)
        file_name = begin
          CommandKit::Inflector.underscore(CommandKit::Inflector.demodularize(name))
        rescue ArgumentError
          refuse("#{name} is not a command name.")
        end
        gem_constant("#{gem_module}::CLI::Commands::#{CommandKit::Inflector.camelize(file_name)}")
      end
    end
  end
end
