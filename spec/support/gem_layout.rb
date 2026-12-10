## Writes gem layouts in the current directory.
##
##   write_gem("my_gem", "MyGem")
##   # my_gem.gemspec, lib/my_gem.rb with a Zeitwerk loader, and lib/my_gem/version.rb
module GemLayout
  UNLOADABLE_LOCKFILE = <<~LOCK.freeze
    GEM
      remote: https://rubygems.org/
      specs:
        gempilot_no_such_gem (1.0.0)

    PLATFORMS
      ruby

    DEPENDENCIES
      gempilot_no_such_gem
  LOCK

  BROKEN_ENTRY = %(raise "broken entry file"\n).freeze

  ## Writes a second gem's entry file and directory under +lib+.
  ##
  ##   write_rival_gem
  ##   # lib/other.rb and lib/other/
  def write_rival_gem
    write_file("lib/other.rb", "module Other; end\n")
    Pathname("lib/other").mkpath
  end

  ## Writes +content+ to +path+, creating the directories above it.
  ##
  ##   write_file("lib/my_gem/services/auth.rb", "# placeholder\n")
  def write_file(path, content = "")
    Pathname(path).tap { it.dirname.mkpath }.write(content)
  end

  ## Writes a gem gempilot can load: its gemspec, a version file, and an entry
  ## file. The entry file sets up a Zeitwerk loader inside +modules+, after running +configuration+ on it,
  ## unless +entry+ gives its source.
  ##
  ##   write_gem("my-gem", "My", "Gem", version: "1.2.3")
  ##   # my-gem.gemspec, lib/my/gem.rb and lib/my/gem/version.rb defining My::Gem::VERSION = "1.2.3"
  ##
  ##   write_gem("html_utils", "HTMLUtils", configuration: inflect("html_utils" => "HTMLUtils"))
  ##   write_gem("my_gem", "MyGem", entry: loaderless_entry("MyGem"))
  def write_gem(name, *modules, version: "0.0.1", configuration: "", entry: zeitwerk_entry(*modules, configuration:))
    require_path = name.tr("-", "/")
    write_file("#{name}.gemspec", "Gem::Specification.new { |s| s.name = #{name.dump} }\n")
    write_version_file(require_path, *modules, version:)
    write_entry_file(require_path, entry)
  end

  ## Writes +lib/<require_path>/version.rb+ defining VERSION inside +modules+.
  ##
  ##   write_version_file("my/gem", "My", "Gem", version: "2.0.0")
  ##   # lib/my/gem/version.rb defining My::Gem::VERSION = "2.0.0"
  def write_version_file(require_path, *modules, version: "0.0.1")
    write_file("lib/#{require_path}/version.rb", nest(modules, "VERSION = #{version.dump}.freeze"))
  end

  ## Writes the gem's entry file, +lib/<require_path>.rb+.
  ##
  ##   write_entry_file("my_gem", loaderless_entry("MyGem"))
  def write_entry_file(require_path, source)
    write_file("lib/#{require_path}.rb", source)
  end

  ## Loader configuration that teaches the gem's inflector +inflections+.
  ##
  ##   inflect("html_utils" => "HTMLUtils")
  ##   # => "loader.inflector.inflect(\"html_utils\" => \"HTMLUtils\")"
  def inflect(inflections)
    "loader.inflector.inflect(#{inflections.map { |file, name| "#{file.dump} => #{name.dump}" }.join(", ")})"
  end

  ## The source of an entry file that defines +modules+ and sets up no loader.
  ##
  ##   loaderless_entry("MyGem")
  ##   # => "module MyGem\nend\n"
  def loaderless_entry(*modules)
    nest(modules, "")
  end

  ## The source of an entry file that sets up a Zeitwerk loader inside
  ## +modules+. +configuration+ is Ruby run on +loader+ before it is set up; +before+ runs before the modules open.
  ##
  ##   zeitwerk_entry("MyGem", configuration: inflect("api" => "API"))
  ##   # => "require \"zeitwerk\"\n\nmodule MyGem\n  Zeitwerk::Loader.for_gem.tap do |loader|\n..."
  def zeitwerk_entry(*modules, configuration: "", before: "")
    extended = modules[...-1].join("::")
    constructor = modules.one? ? "Zeitwerk::Loader.for_gem" : "Zeitwerk::Loader.for_gem_extension(#{extended})"
    loader = "#{constructor}.tap do |loader|\n  #{configuration}\n  loader.setup\nend"
    %(require "zeitwerk"\n#{before}\n#{nest(modules, loader)})
  end

  ## Gives the gem in the current directory a bundle that loads: zeitwerk, at the version installed here.
  ##
  ##   write_loadable_bundle
  ##   # Gemfile and Gemfile.lock naming zeitwerk
  def write_loadable_bundle
    write_file("Gemfile", %(source "https://rubygems.org"\ngem "zeitwerk"\n))
    write_file("Gemfile.lock", <<~LOCK)
      GEM
        remote: https://rubygems.org/
        specs:
          zeitwerk (#{Zeitwerk::VERSION})

      PLATFORMS
        ruby

      DEPENDENCIES
        zeitwerk
    LOCK
  end

  ## Gives the gem in the current directory a bundle that can't be loaded.
  ##
  ##   write_unloadable_bundle
  ##   # Gemfile and Gemfile.lock naming a gem that doesn't exist
  def write_unloadable_bundle
    write_file("Gemfile", %(source "https://rubygems.org"\ngem "gempilot_no_such_gem"\n))
    write_file("Gemfile.lock", UNLOADABLE_LOCKFILE)
  end

  private

  def nest(modules, body)
    modules.reverse.reduce(body) do |inner, name|
      ["module #{name}", *inner.lines(chomp: true).map { it.empty? ? it : "  #{it}" }, "end"].join("\n")
    end.concat("\n")
  end
end
