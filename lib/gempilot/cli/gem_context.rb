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

      # Detect rspec by its canonical config files rather than the mere
      # presence of a spec/ directory, which a minitest project may also have.
      def detect_test_framework
        return :rspec if File.exist?(".rspec") || File.exist?(File.join("spec", "spec_helper.rb"))

        :minitest
      end

      def project
        @project ||= Project.new(name: @gem_name)
      end

      # The gem's module, as the gem's own Zeitwerk loader names it.
      def gem_module
        @gem_module ||= begin
          project.module_name
        rescue Project::ProjectIntrospectionError => e
          refuse(e.message)
        end
      end

      # A constant inside the gem, its files named by the gem's Zeitwerk loader.
      def gem_constant(input)
        constant = GemConstant.new(input:, gem_module:, require_path: @require_path)
        refuse("#{input} is not a constant name.") unless constant_path?(constant.qualified)
        refuse("#{input} is the gem's own namespace; name something inside it.") if constant.own_parts.empty?

        constant.with(file_names: file_names_for(constant))
      end

      # A command's constant under the gem's CLI::Commands. A name given as a file name (+deploy+) is the
      # constant the gem's loader reads that file as; a name given as a constant (+Deploy+) is used as it is.
      def command_constant(name)
        last = name.split("::").last.to_s
        refuse("#{name.inspect} is not a command name.") if last.empty?

        constant = constant_path?(last) ? last : ask_loader { loader_names.command_constant(last) }
        gem_constant("#{gem_module}::CLI::Commands::#{constant}")
      end

      def file_names_for(constant)
        namespace = constant.qualified.delete_suffix("::#{constant.own_parts.join("::")}")
        directory = Pathname(constant.base_directory).expand_path.to_s
        answers = ask_loader { loader_names.file_names(directory, namespace, constant.own_parts) }
        answers.map { it.is_a?(String) ? it : refuse(unreadable(it)) }
      end

      def unreadable(answer)
        if answer.key?("ambiguous")
          names = answer.fetch("ambiguous").join(" and ")
          return "The gem's loader inflects #{names} both as #{answer.fetch("segment")}."
        end

        path = Pathname(answer.fetch("path")).relative_path_from(Pathname.pwd)
        "Zeitwerk reads #{path} as #{answer.fetch("read_as") || "nothing (it is ignored)"}, " \
          "not #{answer.fetch("constant")}."
      end

      def loader_names
        @loader_names ||= LoaderNames.new(project)
      end

      def ask_loader
        begin
          yield
        rescue GemLoaders::Error => e
          refuse("Could not ask #{@gem_name}'s Zeitwerk loader: #{e.message}")
        end
      end

      # Whether Ruby accepts +path+ as a constant path.
      def constant_path?(path)
        begin
          !path.empty? && path.split("::", -1).none?(&:empty?) && Module.new.const_defined?(path, false).then { true }
        rescue NameError
          false
        end
      end

      def refuse(message)
        puts colors.red(message)
        exit 1
      end
    end
  end
end
