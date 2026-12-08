## Reads files generated into the current directory.
##
##   read("test_gem/bin/console") # => "#!/usr/bin/env ruby\n..."
module FileHelpers
  def read(path) = File.read(path)
end
