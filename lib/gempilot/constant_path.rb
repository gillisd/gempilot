module Gempilot
  ## Tells whether a string is a constant path Ruby accepts, by asking Ruby.
  ##
  ##   Gempilot::ConstantPath.valid?("HTMLUtils::Parser") # => true
  ##   Gempilot::ConstantPath.valid?("html_utils")        # => false
  ##   Gempilot::ConstantPath.valid?("HTMLUtils::")       # => false
  module ConstantPath
    class << self
      def valid?(path)
        segments = path.split("::")
        !segments.empty? && segments.join("::") == path && segments.all? { constant_name?(it) }
      end

      private

      def constant_name?(name)
        begin
          Module.new.const_defined?(name, false)
          true
        rescue NameError
          false
        end
      end
    end
  end
end
