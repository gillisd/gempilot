## Loads a gemspec in a child Ruby process, outside the test's bundle, and returns its files or executables, sorted.
##
##   include GemspecFiles
##
##   gemspec_files("my_gem/my_gem.gemspec")
##   # => ["LICENSE.txt", "README.md", "lib/my_gem.rb", "lib/my_gem/version.rb"]
##   gemspec_executables("my_gem/my_gem.gemspec") # => []
##   gemspec_files("my_gem/my_gem.gemspec", from: ".") # the same list, loaded from another directory
module GemspecFiles
  def gemspec_files(gemspec, from: File.dirname(gemspec))
    gemspec_list(gemspec, "files", from)
  end

  def gemspec_executables(gemspec, from: File.dirname(gemspec))
    gemspec_list(gemspec, "executables", from)
  end

  private

  def gemspec_list(gemspec, attribute, from)
    script = "require 'stringio'; $stderr = StringIO.new; spec = Gem::Specification.load(ARGV[0]); " \
             "spec or (puts $stderr.string; exit 1); puts spec.#{attribute}"
    path = File.expand_path(gemspec)
    result = Gempilot::Shell.capture(RbConfig.ruby, "-e", script, path, chdir: from, unbundled: true)
    raise "Loading #{gemspec} failed:\n#{result.output}" unless result.success?

    result.output.lines(chomp: true).sort
  end
end
