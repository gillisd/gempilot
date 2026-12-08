require "stringio"

## Runs the described command with no arguments, typing +keystrokes+ at its prompts.
##
##   RSpec.describe Gempilot::CLI::Commands::New do
##     include InteractiveHelpers
##
##     it "asks what to generate" do
##       expect(answer_prompts("1\nWidget\n")).to include("What kind of component")
##     end
##   end
module InteractiveHelpers
  ## Returns everything the command printed.
  ##
  ##   answer_prompts("3\ndeploy\n") # => "What kind of component do you want to add?\n..."
  def answer_prompts(keystrokes)
    out = StringIO.new
    described_class.new(stdin: StringIO.new(keystrokes), stdout: out).main([])
    out.string
  end
end
