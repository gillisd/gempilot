## Loads a gemspec in a child Ruby process and lists what it would package.
##
##   include GemspecFiles
##
##   gemspec_files("my_gem/my_gem.gemspec")       # => ["LICENSE.txt", "README.md", "lib/my_gem.rb"]
##   gemspec_executables("my_gem/my_gem.gemspec") # => []
module GemspecFiles
  def gemspec_files(gemspec)
    gemspec_list(gemspec, "files")
  end

  def gemspec_executables(gemspec)
    gemspec_list(gemspec, "executables")
  end

  private

  def gemspec_list(gemspec, attribute)
    script = "puts Gem::Specification.load(ARGV[0]).#{attribute}"
    path = File.expand_path(gemspec)
    result = Gempilot::Shell.capture(RbConfig.ruby, "-e", script, path, chdir: File.dirname(path), unbundled: true)
    raise "Loading #{gemspec} failed:\n#{result.output}" unless result.success?

    result.output.lines(chomp: true).sort
  end
end
