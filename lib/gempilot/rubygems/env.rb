module Gempilot
  module Rubygems
    # Finds the default gems: the gems that ship with Ruby.
    #
    #   Gempilot::Rubygems::Env.new.all_default_gems.map(&:name).include?("json")
    #   # => true
    class Env
      def default_gems_dir
        Pathname(Gem.default_specifications_dir)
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
