## Loads a gemspec in a child Ruby process, outside the test's bundle, and returns its files or executables, sorted.
## The gemspec's warnings reach the test's stderr; if it fails to load, they are the error's message.
##
##   include GemspecFiles
##
##   # my_gem, scaffolded with --no-exe
##   gemspec_files("my_gem/my_gem.gemspec")
##   # => ["LICENSE.txt", "README.md", "lib/my_gem.rb", "lib/my_gem/version.rb"]
##   gemspec_files("my_gem/my_gem.gemspec", from: "/tmp")
##   # => ["LICENSE.txt", "README.md", "lib/my_gem.rb", "lib/my_gem/version.rb"]
##   gemspec_executables("my_gem/my_gem.gemspec") # => []
module GemspecFiles
  SCRIPT = <<~RUBY.freeze
    require "stringio"
    $stderr = StringIO.new
    spec = Gem::Specification.load(ARGV.fetch(0))
    captured = $stderr.string
    $stderr = STDERR
    unless spec
      puts captured
      exit 1
    end
    warn captured unless captured.empty?
    puts spec.public_send(ARGV.fetch(1))
  RUBY

  def gemspec_files(gemspec, from: File.dirname(gemspec))
    gemspec_list(gemspec, "files", from)
  end

  def gemspec_executables(gemspec, from: File.dirname(gemspec))
    gemspec_list(gemspec, "executables", from)
  end

  private

  def gemspec_list(gemspec, attribute, from)
    path = File.expand_path(gemspec)
    result = Gempilot::Shell.capture(RbConfig.ruby, "-e", SCRIPT, path, attribute, chdir: from, unbundled: true)
    raise "Loading #{gemspec} failed:\n#{result.output}" unless result.success?

    result.output.lines(chomp: true).sort
  end
end
