require "stringio"

## Scaffolds gems with +Gempilot::CLI::GemScaffold+, answering every prompt up front.
##
##   RSpec.describe Gempilot::CLI::GemScaffold do
##     include ScaffoldHelpers
##
##     subject(:command) { described_class.new(stdout: StringIO.new) }
##
##     it "writes a gemspec" do
##       command.main(scaffold_arguments("my_gem"))
##       expect(Pathname("my_gem/my_gem.gemspec")).to exist
##     end
##   end
module ScaffoldHelpers
  ## The arguments that scaffold +name+ without prompting; +options+ go before the name.
  ##
  ##   scaffold_arguments("html_utils", "--module", "HTMLUtils").last(3)
  ##   # => ["--module", "HTMLUtils", "html_utils"]
  def scaffold_arguments(name, *options)
    ["--author", "Test Author", "--email", "test@example.com",
     "--summary", "A test gem", "--ruby-version", "3.4.8",
     "--test", "minitest", "--no-exe", "--no-git", *options, name]
  end

  ## Scaffolds +name+ with the including group's +command+, and returns its exit status.
  ##
  ##   scaffold("html_utils", "--module", "HTML::Utils") # => 1
  def scaffold(name, *options)
    command.main(scaffold_arguments(name, *options))
  end

  ## Scaffolds a real gem to use as a fixture, in a directory named after it.
  ##
  ##   scaffold_gem("html_utils", "--module", "HTMLUtils")
  ##   # html_utils/html_utils.gemspec, html_utils/lib/html_utils.rb, ...
  def scaffold_gem(name, *options)
    Gempilot::CLI::GemScaffold.new(stdout: StringIO.new).main(scaffold_arguments(name, *options))
  end
end
