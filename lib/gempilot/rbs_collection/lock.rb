require "bundler"
require "yaml"

module Gempilot
  class RBSCollection
    ## An +rbs_collection.lock.yaml+, checked against the Gemfile.lock it was resolved from. When
    ## the bundle has moved on from a version the lock pins from RubyGems, +rbs collection install+
    ## logs a warning, leaves out that gem's dependencies and succeeds, so #verify raises first.
    ##
    ##   # rbs_collection.lock.yaml pins rbs 4.2.0; Gemfile.lock has rbs 4.4.1
    ##   lock = Gempilot::RBSCollection::Lock.new("rbs_collection.lock.yaml")
    ##   lock.stale_pins # => ["rbs 4.2.0, but the bundle has 4.4.1"]
    ##   lock.verify
    ##   # Gempilot::RBSCollection::Lock::Stale: rbs_collection.lock.yaml pins rbs 4.2.0, but the bundle
    ##   # has 4.4.1. rbs would install it without those gems' dependencies: run rake rbs:collection:update
    ##   # to re-resolve the lock
    class Lock
      ## Raised by #verify for a lock that pins a gem at a version the bundle no longer has.
      class Stale < StandardError; end

      def initialize(path)
        @path = Pathname(path)
      end

      ## Each gem the lock pins from RubyGems at a version other than the bundle's, as
      ## "name pinned, but the bundle has bundled"; empty when there is no lock yet.
      def stale_pins
        return [] unless path.file?

        # Only a gem the bundle still has is compared: one it dropped counts as its pinned version.
        rubygems_pins.filter_map do |name, pinned|
          bundled = bundled_versions.fetch(name, pinned)
          "#{name} #{pinned}, but the bundle has #{bundled}" unless bundled == pinned
        end
      end

      ## Returns the lock, or raises Stale naming each stale pin.
      def verify
        stale = stale_pins
        return self if stale.empty?

        raise Stale, "#{path.basename} pins #{stale.join("; ")}. rbs would install it without those gems' " \
                     "dependencies: run rake rbs:collection:update to re-resolve the lock"
      end

      private

      attr_reader :path

      def settings = @settings ||= YAML.safe_load_file(path) || {}

      # Versions from the gem collection or stdlib name signatures, not the gem, so only
      # RubyGems pins compare with the bundle.
      def rubygems_pins
        settings.fetch("gems", []).filter_map do |entry|
          [entry["name"], entry["version"].to_s] if entry.dig("source", "type") == "rubygems"
        end
      end

      def bundled_versions
        @bundled_versions ||= begin
          gemfile_lock = path.dirname / settings.fetch("gemfile_lock_path", "Gemfile.lock")
          specs = gemfile_lock.file? ? Bundler::LockfileParser.new(gemfile_lock.read).specs : []
          specs.to_h { [it.name, it.version.to_s] }
        end
      end
    end
  end
end
