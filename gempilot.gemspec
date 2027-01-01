require_relative "lib/gempilot/version"

Gem::Specification.new do |spec|
  spec.name = "gempilot"
  spec.version = Gempilot::VERSION
  spec.authors = ["David Gillis"]
  spec.email = ["david@flipmine.com"]
  spec.homepage = "https://github.com/gillisd/gempilot"
  spec.summary = "A toolkit for creating, managing, and releasing your own rubygems"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 4.0"

  spec.metadata["homepage_uri"] = spec.homepage

  runtime_paths = ["lib", "exe", "sig", "data", "README.md", "LICENSE.txt"]
  root = Pathname(__dir__)
  files = IO.popen(["git", "ls-files", "-z"], chdir: root, err: IO::NULL) { |ls|
    ls.readlines("\x0", chomp: true)
  }
  if files.empty?
    globbed = root.glob("**/*", File::FNM_DOTMATCH).reject(&:directory?)
    files = globbed.map { |path| path.relative_path_from(root).to_s }
  end
  spec.files = files.select { |f| runtime_paths.include?(Pathname(f).descend.first.to_s) }
  spec.bindir = "exe"
  spec.executables = spec.files.grep(%r{\Aexe/}) { |f| File.basename(f) }
  spec.require_paths = ["lib"]

  spec.add_dependency "command_kit"
  spec.add_dependency "prism"
  spec.add_dependency "rake"
  spec.add_dependency "zeitwerk", ">= 2.6.14"
  spec.metadata["rubygems_mfa_required"] = "true"
end
