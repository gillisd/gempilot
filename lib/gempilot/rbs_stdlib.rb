module Gempilot
  ## The standard libraries the bundle's +rbs+ ships signatures for, as
  ## +rbs collection+ sees them. A library rbs retired, into a bundled gem or into
  ## core, is not among them.
  ##
  ##   stdlib = Gempilot::RBSStdlib.new
  ##   stdlib.include?("net-http")  # => true
  ##   stdlib.include?("logger")    # => false
  ##   stdlib.retired?("logger")    # => true
  ##   stdlib.resolve("net/https")  # => "net-http"
  class RBSStdlib
    # rbs asks for these to be deleted from rbs_collection.yaml:
    # RBS::Collection::Config::LockfileGenerator::ALUMNI_STDLIBS, plus the names its
    # #assign_stdlib handles by hand: bigdecimal-math and kconv (deprecated) and set (now core).
    DEPRECATED = %w[bigdecimal-math kconv set].freeze
    private_constant :DEPRECATED

    def include?(name)
      !retired?(name) && !stdlib_source.has?(name, nil).nil?
    end

    def retired?(name)
      retired_names.include?(name)
    end

    ## The library a require +path+ loads, named the way +rbs_collection.yaml+ names it, or
    ## +nil+ when that is not among these libraries. RubyGems names the gem that holds the file;
    ## other libraries go by rbs's name, the hyphenated path (+cgi/escape+ is +cgi-escape+) or
    ## its first segment (+digest/sha2+ is +digest+).
    ##
    ##   Gempilot::RBSStdlib.new.resolve("io/console") # => "io-console"
    def resolve(path)
      candidates = [Gem.find_default_spec(path)&.name, Gem::Specification.find_by_path(path)&.name,
                    *hyphenated_prefixes(path), path.split("/").first]
      candidates.compact.find { include?(it) }
    end

    private

    def stdlib_source
      require "rbs"
      RBS::Collection::Sources::Stdlib.instance
    end

    def retired_names
      @retired_names ||= begin
        require "rbs"
        RBS::Collection::Config::LockfileGenerator::ALUMNI_STDLIBS.keys + DEPRECATED
      end
    end

    def hyphenated_prefixes(path)
      segments = path.split("/")
      segments.size.downto(2).map { segments.first(it).join("-") }
    end
  end
end
