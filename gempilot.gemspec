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
  files = IO.popen(["git", "ls-files", "-z", "--", *runtime_paths], chdir: __dir__, err: IO::NULL) { |ls|
    ls.readlines("\x0", chomp: true)
  }
  if files.empty?
    files = Dir.glob("{lib,exe,sig,data}/**/*", base: __dir__)
    files = files.select { |f| File.file?(File.join(__dir__, f)) }
    files.push("README.md", "LICENSE.txt")
  end
  spec.files = files
  spec.bindir = "exe"
  spec.executables = spec.files.grep(%r{\Aexe/}) { |f| File.basename(f) }
  spec.require_paths = ["lib"]

  spec.add_dependency "command_kit"
  spec.add_dependency "prism"
  spec.add_dependency "rake"
  spec.add_dependency "zeitwerk", ">= 2.6.14"
  spec.metadata["rubygems_mfa_required"] = "true"
end
