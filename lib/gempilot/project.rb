module Gempilot
  ## Reads a gem's name, module and version. The name comes from its +lib+ directory;
  ## the module and version come from the gem's own Zeitwerk loader, so the module is spelled the way the gem spells it.
  ##
  ##   project = Gempilot::Project.new("/home/ada/html_utils")
  ##   project.name          # => "html_utils"
  ##   project.module_name   # => "HTMLUtils"
  ##   project.version_value # => "1.2.3"
  class Project
    class ProjectIntrospectionError < Gempilot::Error; end

    # The constant the gem's loader expects for the gem's entry file, and the VERSION it holds. A loader that
    # doesn't read version.rb as VERSION leaves the constant undefined, so the file is loaded directly. A
    # version that can't be read leaves the module known.
    MODULE_AND_VERSION = <<~'RUBY'.freeze
      entry_file, version_file = arguments.map { |argument| Pathname(argument) }
      namespace = loaders.filter_map { |loader| loader.cpath_expected_at(entry_file) }.first
      raise "no loader manages #{entry_file}" unless namespace

      owner = Object.const_get(namespace)
      version, version_error = begin
        load version_file.to_s if version_file.exist? && !owner.const_defined?(:VERSION, false)
        [(owner.const_get(:VERSION, false) if owner.const_defined?(:VERSION, false)), nil]
      rescue ScriptError, StandardError => e
        [nil, "#{e.class}: #{e.message}"]
      end
      { "module" => namespace, "version" => (version if version.is_a?(String)),
        "version_class" => version.class.name, "version_error" => version_error }
    RUBY
    private_constant :MODULE_AND_VERSION

    attr_reader :root

    def initialize(root = Dir.pwd, name: nil)
      @root = Pathname(root)
      @declared_name = name
      @verifications = Set.new
    end

    def lib
      root.join("lib")
          .tap { verify_existence! it }
    end

    def lib_project
      @lib_project ||= fetch_lib_project
    end

    def name
      @declared_name || project_segments.join("-")
    end

    def require_path
      name.tr("-", "/")
    end

    ## The gem's entry file, +lib/<require path>.rb+.
    ##
    ##   Gempilot::Project.new("/home/ada/html_utils").entry_file
    ##   # => #<Pathname:/home/ada/html_utils/lib/html_utils.rb>
    def entry_file
      lib.join("#{require_path}.rb").tap { verify_existence! it }
    end

    def module_name
      loader_answer.fetch("module")
    end

    def version
      @version ||= fetch_version
    end

    def refresh_version!
      @loader_answer = nil
      @version = fetch_version
    end

    def increment_version
      version.next_version
    end

    def version_tag = version.tag

    def version_value = version.value

    ## The gem's Gemfile.lock, which lists the gem itself at its version; nil when it has none.
    ##
    ##   Gempilot::Project.new("/home/ada/html_utils").lockfile
    ##   # => #<Pathname:/home/ada/html_utils/Gemfile.lock>
    def lockfile
      path = root / "Gemfile.lock"
      path if path.file?
    end

    ## The git operations for releasing the current version, which commit and reset the
    ## Gemfile.lock along with the version file.
    ##
    ##   Gempilot::Project.new("/home/ada/html_utils").versioning.create
    ##
    ##   $ git show --name-only --format=%s HEAD
    ##   Bump version to 1.2.3
    ##
    ##   Gemfile.lock
    ##   lib/html_utils/version.rb
    def versioning = VersionTag.new(version, lockfile:)

    def write_version!(old_version, new_version)
      with_version_file do |f|
        source = f.read

        abort "Expected to find #{old_version.value} in #{f.path} but did not" unless source.include?(old_version.value)

        f.rewind
        f.write source.gsub(old_version.value, new_version.value)
      end
    end

    private

    def project_segments
      lib_project.relative_path_from(lib).each_filename.to_a
    end

    def with_version_file
      version.path.open(File::RDWR, 0o644) do |f|
        f.flock File::LOCK_EX
        yield f
        f.truncate(f.pos)
      end
    end

    def fetch_lib_project
      case @declared_name
      in String then declared_lib_project
      in nil then discover_lib_project
      end
    end

    def declared_lib_project
      name_segments = @declared_name.split("-")
      lib.join(*name_segments).tap { verify_existence! it }
    end

    def discover_lib_project
      dirs = shallowest_entry_dirs
      case dirs.count
      in 0 then raise ProjectIntrospectionError, "Could not identify project dir"
      in (2..)
        msg = "Found more than one possible project name:\n  - #{dirs.join("\n  - ")}"
        raise ProjectIntrospectionError, msg
      in 1 then dirs.first
      end
    end

    def shallowest_entry_dirs
      entry_dirs.group_by { depth_below_lib(it) }
                .min_by(&:first)
                &.last || []
    end

    def entry_dirs
      lib.glob("**/*.rb")
         .map { it.sub_ext("") }
         .select(&:directory?)
    end

    def depth_below_lib(path)
      path.relative_path_from(lib).each_filename.count
    end

    def fetch_version
      path = version_file.tap { verify_existence! it }
      value = loader_answer.fetch("version")
      if (error = loader_answer["version_error"])
        raise ProjectIntrospectionError, "Could not read #{path}: #{error}"
      end

      unless value
        found = loader_answer.fetch("version_class")
        raise ProjectIntrospectionError, "Expected #{path} to define #{module_name}::VERSION as a String, not #{found}"
      end

      Version.new(path:, value:)
    end

    def version_file
      entry_file.sub_ext("").join("version.rb")
    end

    def loader_answer
      @loader_answer ||= ask_loader
    end

    # Asked in a child Ruby, so every read is a fresh one and loading the gem never touches this process.
    def ask_loader
      begin
        GemLoaders.new(self).ask(MODULE_AND_VERSION, entry_file.realpath.to_s, version_file.expand_path.to_s)
      rescue GemLoaders::Error => e
        raise ProjectIntrospectionError, "Could not read the module and version from the gem's loader: #{e.message}"
      end
    end

    def verify_existence!(path)
      return true if @verifications.member? path

      raise ProjectIntrospectionError, "Expected #{path} to exist but does not" unless path.exist?

      @verifications.add path
    end
  end
end
