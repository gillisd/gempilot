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

  def write_rival_gem
    Pathname("lib/other").mkpath
    Pathname("lib/other.rb").write("module Other; end\n")
  end

  ## Writes +content+ to +path+, creating the directories above it.
  ##
  ##   write_file("lib/my_gem/services/auth.rb", "# placeholder\n")
  def write_file(path, content = "")
    Pathname(path).tap { it.dirname.mkpath }.write(content)
  end

  ## Writes a gem gempilot can load: its gemspec, a version file, and an entry
  ## file that sets up a Zeitwerk loader inside +modules+.
  ##
  ##   write_gem("my-gem", "My", "Gem", version: "1.2.3")
  ##   # my-gem.gemspec, lib/my/gem.rb and lib/my/gem/version.rb defining My::Gem::VERSION = "1.2.3"
  def write_gem(name, *modules, version: "0.0.1")
    require_path = name.tr("-", "/")
    write_gemspec(name)
    write_version_file(require_path, *modules, version:)
    write_entry_file(require_path, zeitwerk_entry(*modules))
  end

  ## Writes +<name>.gemspec+.
  ##
  ##   write_gemspec("my_gem")
  def write_gemspec(name)
    write_file("#{name}.gemspec", "Gem::Specification.new { |s| s.name = #{name.dump} }\n")
  end

  ## Writes +lib/<require_path>/version.rb+ defining VERSION inside +modules+.
  ##
  ##   write_version_file("my/gem", "My", "Gem")
  ##   # lib/my/gem/version.rb defining My::Gem::VERSION = "0.0.1"
  def write_version_file(require_path, *modules, version: "0.0.1")
    write_file("lib/#{require_path}/version.rb", nest(modules, "VERSION = #{version.dump}.freeze"))
  end

  ## Writes the gem's entry file, +lib/<require_path>.rb+.
  ##
  ##   write_entry_file("my_gem", "module MyGem; end\n")
  def write_entry_file(require_path, source)
    write_file("lib/#{require_path}.rb", source)
  end

  ## The source of an entry file that sets up a Zeitwerk loader inside
  ## +modules+. +configuration+ is Ruby run on +loader+ before it is set up.
  ##
  ##   zeitwerk_entry("MyGem", configuration: 'loader.inflector.inflect("api" => "API")')
  ##   # => "require \"zeitwerk\"\nmodule MyGem\n  Zeitwerk::Loader.for_gem.tap do |loader|\n..."
  def zeitwerk_entry(*modules, configuration: "")
    constructor = modules.one? ? "Zeitwerk::Loader.for_gem" : "Zeitwerk::Loader.for_gem_extension(#{modules.first})"
    loader = "#{constructor}.tap do |loader|\n  #{configuration}\n  loader.setup\nend"
    %(require "zeitwerk"\n#{nest(modules, loader)})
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
    source = modules.reverse.reduce(body) { |inner, name| "module #{name}\n#{inner.gsub(/^(?=.)/, "  ")}\nend" }
    "#{source}\n"
  end
end
