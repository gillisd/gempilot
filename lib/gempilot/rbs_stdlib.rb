module Gempilot
  ## Lists the standard libraries that the bundle's +rbs+ ships signatures for, by
  ## the names an +rbs_collection.yaml+ entry uses.
  ##
  ##   Gempilot::RBSStdlib.new.names.first(3) # => ["abbrev", "base64", "benchmark"]
  class RBSStdlib
    def names
      @names ||= (Pathname(Gem::Specification.find_by_name("rbs").gem_dir) / "stdlib")
                 .children.select(&:directory?).map { it.basename.to_s }.sort
    end
  end
end
