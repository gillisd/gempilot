module Gempilot
  ## The standard libraries the bundle's +rbs+ ships signatures for, as
  ## +rbs collection+ sees them. A library rbs retired into a bundled gem is not
  ## among them: its signatures come with the gem through +Gemfile.lock+.
  ##
  ##   stdlib = Gempilot::RBSStdlib.new
  ##   stdlib.include?("net-http") # => true
  ##   stdlib.include?("logger")   # => false
  ##   stdlib.retired?("logger")   # => true
  class RBSStdlib
    # rbs asks for these to be deleted from rbs_collection.yaml:
    # RBS::Collection::Config::LockfileGenerator::ALUMNI_STDLIBS, plus the names its
    # #assign_stdlib handles by hand: bigdecimal-math (deprecated) and set (now core).
    DEPRECATED = %w[bigdecimal-math set].freeze
    private_constant :DEPRECATED

    def include?(name)
      !retired?(name) && !RBS::Collection::Sources::Stdlib.instance.has?(name, nil).nil?
    end

    def retired?(name)
      retired_names.include?(name)
    end

    private

    def retired_names
      @retired_names ||= begin
        require "rbs"
        RBS::Collection::Config::LockfileGenerator::ALUMNI_STDLIBS.keys + DEPRECATED
      end
    end
  end
end
