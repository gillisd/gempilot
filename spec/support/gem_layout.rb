## Writes gem layouts under +lib/+ in the current directory.
module GemLayout
  def write_rival_gem
    Pathname("lib/other").mkpath
    Pathname("lib/other.rb").write("module Other; end\n")
  end

  ## Writes +lib/<require_path>/version.rb+ defining VERSION inside +modules+.
  ##
  ##   write_version_file("my/gem", "My", "Gem")
  ##   # lib/my/gem/version.rb: module My; module Gem; VERSION = "0.0.1".freeze; end; end
  def write_version_file(require_path, *modules)
    source = modules.reverse.reduce(%(VERSION = "0.0.1".freeze)) do |inner, name|
      "module #{name}\n#{inner.gsub(/^/, "  ")}\nend"
    end
    Pathname("lib/#{require_path}").mkpath
    Pathname("lib/#{require_path}/version.rb").write("#{source}\n")
  end

  ## Writes the files gempilot reads a gem from: its gemspec and its version file.
  ##
  ##   write_gem("html_utils", "HTMLUtils")
  ##   # html_utils.gemspec, and lib/html_utils/version.rb defining HTMLUtils::VERSION
  def write_gem(name, *modules)
    Pathname("#{name}.gemspec").write("Gem::Specification.new { |s| s.name = #{name.dump} }")
    write_version_file(name.tr("-", "/"), *modules)
  end
end
