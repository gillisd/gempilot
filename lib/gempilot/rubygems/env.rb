module Gempilot
  module Rubygems
    # Finds the default gems (the gems that ship with Ruby) that a bundle's lockfile locks,
    # the current bundle's unless you name another.
    #
    #   Gempilot::Rubygems::Env.new(lockfile: "my_gem/Gemfile.lock").default_gems.map(&:name)
    #   # => ["prism", "tsort"]
    class Env
      def initialize(lockfile: Bundler.default_lockfile)
        @lockfile = Pathname(lockfile)
      end

      def default_gems_dir
        Pathname(Gem.default_specifications_dir)
      end

      def default_gems
        index = all_default_gems.to_h { [it.name, it] }
        Bundler::LockfileParser
          .new(@lockfile.read)
          .specs
          .select { index.key? it.name }
          .uniq(&:name)
      end

      def all_default_gems
        @all_default_gems ||= begin
          default_gems_dir
            .children
            .map(&:to_s)
            .map { load_spec it }
        end
      end

      private

      def load_spec(body)
        # noinspection RubyMismatchedReturnType
        Gem::Specification.load body
      end
    end
  end
end
