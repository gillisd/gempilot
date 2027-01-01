require "yaml"

## What the running Psych does with YAML whose handling changed between Ruby 4.0's
## Psych and Ruby 4.1's, so a spec can pin the outcome for the Psych it runs on.
##
##   PsychBehavior.reads_marked_text_whole?    # => true under Ruby 4.1, false under Ruby 4.0
##   PsychBehavior.safe_loads_ordered_maps?    # => false under Ruby 4.1, true under Ruby 4.0
module PsychBehavior
  module_function

  ## Whether a byte order mark leaves the rest of the text readable, rather than
  ## cutting it off after the first line.
  def reads_marked_text_whole?
    YAML.safe_load("#{0xFEFF.chr(Encoding::UTF_8)}a: 1\nb: 2\n") == { "a" => 1, "b" => 2 }
  end

  ## Whether safe_load loads an ordered map (+!!omap+) instead of refusing it.
  def safe_loads_ordered_maps?
    begin
      YAML.safe_load("!!omap [{a: 1}]")
      true
    rescue Psych::DisallowedClass
      false
    end
  end
end
