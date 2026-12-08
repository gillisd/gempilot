module Gempilot
  class CLI
    ## Shared context for commands that operate inside an existing gem.
    module GemContext
      using String::Inflectable

      # Names a file after each of a constant's own segments, the way the gem's Zeitwerk loader reads it: the
      # file the loader's inflections map to the segment, else Zeitwerk's default. A name the loader would read
      # as a different constant is reported instead.
      FILE_NAMES = <<~RUBY.freeze
        gem_directory, base_directory, *pairs = arguments
        loader = loaders.find { |candidate| candidate.cpath_expected_at(gem_directory) }
        raise "no loader manages \#{gem_directory}" unless loader

        inflector = loader.inflector
        defined_names = inflector.respond_to?(:overrides, true) ? inflector.send(:overrides).invert : {}
        segments = pairs.each_slice(2).to_a
        paths = segments.each_with_object([]) do |(segment, default_name), built|
          name = defined_names.fetch(segment, default_name)
          built << [segment, name, (built.last&.at(2) || Pathname(base_directory)).join(name)]
        end
        paths.each_with_index.map do |(segment, name, path), index|
          read_as = inflector.camelize(name, index == paths.size - 1 ? "\#{path}.rb" : path.to_s)
          read_as == segment ? name : { "segment" => segment, "file" => name, "read_as" => read_as }
        end
      RUBY
      private_constant :FILE_NAMES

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
        refuse("#{input} is the gem's own namespace; name something inside it.") if constant.own_parts.empty?

        constant.with(file_names: file_names_for(constant))
      end

      # A command's constant under the gem's CLI::Commands, its files named by the gem's Zeitwerk loader.
      def command_constant(name)
        gem_constant("#{gem_module}::CLI::Commands::#{name.split("::").last.camelize}")
      end

      def file_names_for(constant)
        ask_loader(constant).map do |name|
          next name if name.is_a?(String)

          refuse("Zeitwerk reads #{name.fetch("file")} as #{name.fetch("read_as")}, not #{name.fetch("segment")}, " \
                 "and no inflection in the gem's loader names a file for #{name.fetch("segment")}.")
        end
      end

      def ask_loader(constant)
        pairs = constant.own_parts.flat_map { |segment| [segment, default_file_name(segment)] }
        directories = [project.lib_project.realpath, Pathname(constant.base_directory).expand_path].map(&:to_s)
        begin
          GemLoaders.new(project, quiet: true).ask(FILE_NAMES, *directories, *pairs)
        rescue GemLoaders::Error => e
          refuse("Could not ask #{@gem_name}'s Zeitwerk loader how to name #{constant.qualified}: #{e.message}")
        end
      end

      def default_file_name(segment)
        begin
          segment.underscore
        rescue ArgumentError
          refuse("#{segment} is not a constant name.")
        end
      end

      def refuse(message)
        puts colors.red(message)
        exit 1
      end
    end
  end
end
