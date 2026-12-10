module Gempilot
  ## Asks a gem's own Zeitwerk loader how it names things: the files for a constant, and the constant for a
  ## command's file name. Nothing is guessed; every answer comes from the loader and its inflector.
  ##
  ##   names = Gempilot::LoaderNames.new(Gempilot::Project.new("/home/ada/html_utils"))
  ##   names.file_names("/home/ada/html_utils/lib/html_utils", "HTMLUtils", %w[XMLParser])
  ##   # => ["xml_parser"] when the loader inflects "xml_parser" => "XMLParser"
  class LoaderNames
    # Names each file under a constant the way the gem's Zeitwerk loader reads it. A file the loader already
    # reads as the constant keeps its name. Otherwise a segment's file is the one the loader's own inflections
    # map to it, else the name Zeitwerk's default camelization reads back as it. A path the loader would read as
    # anything else (an ignored or collapsed directory, a segment no inflection covers) is reported instead.
    # Inflections come from Zeitwerk::Inflector's private overrides; Zeitwerk has no public reader for them.
    FILE_NAMES = <<~'RUBY'.freeze
      entry_file, base_directory, namespace, *segments = arguments
      loader = loaders.find { |candidate| candidate.cpath_expected_at(entry_file) }
      raise "no loader manages #{entry_file}" unless loader

      inflector = loader.inflector
      defined = inflector.is_a?(Zeitwerk::Inflector) ? inflector.send(:overrides).group_by(&:last) : {}
      word_start = ->(before, char) { char != char.downcase && (before != before.upcase || ("0".."9").include?(before)) }
      default_name = ->(segment) { segment.each_char.slice_when(&word_start).map { it.join.downcase }.join("_") }
      expected = lambda do |path|
        next loader.cpath_expected_at(path) if path.exist?

        name = inflector.camelize(path.basename(".rb").to_s, path.to_s)
        [expected.(path.parent), name].compact.reject { it == "Object" }.join("::")
      end
      mismatch = ->(path, constant) { { "path" => path.to_s, "read_as" => expected.(path), "constant" => constant } }

      directory = Pathname(base_directory)
      full = [namespace, *segments].join("::")
      known = loader.all_expected_cpaths.find { |path, cpath| cpath == full && path.end_with?(".rb") }&.first
      if known && Pathname(known).sub_ext("").ascend.include?(directory)
        Pathname(known).sub_ext("").relative_path_from(directory).each_filename.to_a
      elsif expected.(directory) == namespace
        segments.each_with_index.map do |segment, index|
          names = defined.fetch(segment, []).map(&:first)
          next { "segment" => segment, "ambiguous" => names } if names.size > 1

          name = names.first || default_name.(segment)
          path = directory.join(index == segments.size - 1 ? "#{name}.rb" : name)
          constant = [namespace, *segments.first(index + 1)].join("::")
          next mismatch.(path, constant) unless expected.(path) == constant

          directory = path
          name
        end
      else
        [mismatch.(directory, namespace)]
      end
    RUBY

    # The constant the gem's loader reads a command's file name as.
    COMMAND_CONSTANT = <<~'RUBY'.freeze
      entry_file, file_name = arguments
      loader = loaders.find { |candidate| candidate.cpath_expected_at(entry_file) }
      raise "no loader manages #{entry_file}" unless loader

      loader.inflector.camelize(file_name, "#{file_name}.rb")
    RUBY
    private_constant :FILE_NAMES, :COMMAND_CONSTANT

    def initialize(project)
      @project = project
    end

    ## The file name for each of +segments+, below +directory+ whose namespace is +namespace+. An entry that
    ## isn't a String is a Hash saying why the loader can't read a file as that segment.
    ##
    ##   names.file_names("/home/ada/my_gem/lib/my_gem", "MyGem", %w[Services Auth]) # => ["services", "auth"]
    def file_names(directory, namespace, segments)
      ask(FILE_NAMES, entry_file, directory, namespace, *segments)
    end

    ## The constant the loader reads +file_name+ as.
    ##
    ##   names.command_constant("deploy") # => "Deploy"
    def command_constant(file_name)
      ask(COMMAND_CONSTANT, entry_file, file_name)
    end

    private

    def ask(question, *arguments)
      GemLoaders.new(@project, quiet: true).ask(question, *arguments)
    end

    def entry_file
      @project.entry_file.to_s
    end
  end
end
