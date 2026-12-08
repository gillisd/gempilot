module Gempilot
  ## Reads a gem's name, module and version from its +lib+ directory. The
  ## module comes from the gem's own +version.rb+, so it is spelled the way the gem spells it.
  ##
  ##   project = Gempilot::Project.new("/home/ada/html_utils")
  ##   project.name          # => "html_utils"
  ##   project.module_name   # => "HTMLUtils"
  ##   project.version_value # => "1.2.3"
  class Project
    class ProjectIntrospectionError < StandardError; end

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
      project_segments.join("-")
    end

    def require_path
      project_segments.join("/")
    end

    def module_name
      version
      @module_name
    end

    def version
      @version ||= fetch_version
    end

    def refresh_version!
      @version = fetch_version
    end

    def increment_version
      version.next_version
    end

    def version_tag = version.tag

    def version_value = version.value

    def write_version!(old_version, new_version)
      with_version_file do |f|
        source = f.read

        unless source.match?(Regexp.escape(old_version.value))
          abort "Expected to find #{old_version.value} in #{f.path} but did not"
        end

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
      path = lib_project.join("version.rb").tap { verify_existence! it }
      owner = version_owner(path)
      @module_name = owner.name

      Version.new(path:, value: owner.const_get(:VERSION, false))
    end

    # The module that version.rb opens and defines VERSION in.
    def version_owner(path)
      modules_opened_by(path).find { defines_version_in?(it, path) } ||
        raise(ProjectIntrospectionError, "Expected #{path} to define a VERSION constant inside a module")
    end

    def defines_version_in?(mod, path)
      mod.name && mod.const_source_location(:VERSION, false)&.first == path.to_s
    end

    # Loads the file the way Ruby would, so it may require other files or open a module in compact form, and
    # returns the modules and classes it opens, in order.
    def modules_opened_by(path)
      opened = []
      trace = TracePoint.new(:class) { opened << it.self if it.path == path.to_s }
      begin
        trace.enable { load_quietly(path) }
      rescue ScriptError, StandardError => e
        raise ProjectIntrospectionError, "Could not load #{path}: #{e.message}"
      end
      opened
    end

    # Loading version.rb a second time redefines VERSION; Ruby's warning about that is muted.
    def load_quietly(path)
      verbose = $VERBOSE
      begin
        $VERBOSE = nil
        load path.to_s
      ensure
        $VERBOSE = verbose
      end
    end

    def verify_existence!(path)
      return true if @verifications.member? path

      raise ProjectIntrospectionError, "Expected #{path} to exist but does not" unless path.exist?

      @verifications.add path
    end
  end
end
