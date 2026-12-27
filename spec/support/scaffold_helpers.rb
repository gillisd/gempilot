require "stringio"

## Scaffolds a new gem in the current directory, without running its setup or committing it.
##
##   scaffold("test_gem")
##   # test_gem/ with Minitest tests, no executable and no git repository
##
##   scaffold("test_gem", "--test", "rspec", "--exe")
##   # test_gem/ with RSpec specs and exe/test_gem
module ScaffoldHelpers
  def scaffold(gem_name, *options)
    Gempilot::CLI::GemScaffold.new(stdout: StringIO.new).main(
      ["--author", "Test Author", "--email", "test@example.com",
       "--summary", "A test gem", "--ruby-version", "3.4.8",
       "--test", "minitest", "--no-exe", "--no-git", *options, gem_name],
    )
  end
end
