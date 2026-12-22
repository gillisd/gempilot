require "spec_helper"

RSpec.describe Gempilot::GemRequires, :tmpdir do
  subject(:gem_requires) { described_class.new(root) }

  let(:root) { Pathname.pwd }

  def write_source(path, source)
    file = root / path
    file.dirname.mkpath
    file.write(source)
  end

  def paths_for(source)
    write_source("lib/my_gem.rb", source)
    gem_requires.paths
  end

  describe "#to_s" do
    it "names the folders it reads" do
      expect(gem_requires.to_s).to eq("lib/ or exe/")
    end

    it "says it skips the files stdlib_exclude matches" do
      expect(described_class.new(root, exclude: ["lib/my_gem/templates/**/*.rb"]).to_s)
        .to eq("lib/ or exe/ outside stdlib_exclude")
    end
  end

  describe "#paths" do
    it "lists a path lib/ requires" do
      expect(paths_for(%(require "json"\n))).to eq(["json"])
    end

    it "lists a nested path as it is written" do
      expect(paths_for(%(require "json/add/core"\n))).to eq(["json/add/core"])
    end

    it "lists a gem that does not ship with Ruby" do
      expect(paths_for(%(require "rake"\n))).to eq(["rake"])
    end

    it "lists a path of the gem's own" do
      expect(paths_for(%(require "my_gem/version"\n))).to eq(["my_gem/version"])
    end

    it "leaves out require_relative" do
      expect(paths_for(%(require_relative "json"\n))).to be_empty
    end

    it "leaves out a require whose path is computed" do
      expect(paths_for(%(name = "json"\nrequire name\n))).to be_empty
    end

    it "lists a require inside a method" do
      expect(paths_for(%(def load! = require("json")\n))).to eq(["json"])
    end

    it "lists a require behind a condition" do
      expect(paths_for(%(require "json" if ENV["X"]\n))).to eq(["json"])
    end

    it "lists a require guarded by rescue" do
      expect(paths_for(%(begin\n  require "socket"\nrescue LoadError\nend\n))).to eq(["socket"])
    end

    it "sorts the paths" do
      source = %(require "socket"\nrequire "json"\nrequire "io/console"\n)
      expect(paths_for(source)).to eq(["io/console", "json", "socket"])
    end

    it "lists a path only a nested file requires" do
      write_source("lib/my_gem/parser.rb", %(require "socket"\n))
      expect(paths_for(%(require "json"\n))).to eq(%w[json socket])
    end

    it "skips a directory whose name ends in .rb" do
      (root / "lib/my_gem/types.rb").mkpath
      expect(paths_for(%(require "json"\n))).to eq(["json"])
    end

    context "when a file in lib/ cannot be parsed" do
      let(:broken) { %(MSG = "it's broken\nrequire "json"\n) }
      let(:line) { broken.lines.index { it.start_with?("require") } + 1 }

      before { write_source("lib/my_gem/broken.rb", broken) }

      it "raises naming the file, the line and the problem" do
        expect { gem_requires.paths }.to raise_error(
          Gempilot::GemRequires::ParseError,
          "lib/my_gem/broken.rb:#{line}: unexpected local variable or method, expecting end-of-input",
        )
      end
    end

    it "lists each path once" do
      write_source("lib/my_gem/parser.rb", %(require "json"\n))
      expect(paths_for(%(require "json"\n))).to eq(["json"])
    end

    it "lists a path an executable requires" do
      write_source("exe/my_gem", %(#!/usr/bin/env ruby\nrequire "optparse"\n))
      expect(gem_requires.paths).to eq(["optparse"])
    end

    it "skips a shell script executable" do
      write_source("exe/my_gem", %(#!/bin/sh\nif [ -z "$X" ]; then echo hi; fi\n))
      expect(gem_requires.paths).to be_empty
    end

    it "skips a binary executable" do
      write_source("exe/my_gem", [0x7F, *"ELF".bytes, 2, 1, 1, 0].pack("C*"))
      expect(gem_requires.paths).to be_empty
    end

    it "skips a directory inside exe/" do
      write_source("exe/my_gem", %(#!/usr/bin/env ruby\nrequire "optparse"\n))
      (root / "exe/support").mkpath
      expect(gem_requires.paths).to eq(["optparse"])
    end

    it "lists a path a .rake file in lib/ requires" do
      write_source("lib/my_gem/tasks/release.rake", %(require "socket"\n))
      expect(paths_for(%(require "json"\n))).to eq(%w[json socket])
    end

    it "lists a path an executable with a direct ruby shebang requires" do
      write_source("exe/my_gem", %(#!/usr/bin/ruby -w\nrequire "optparse"\n))
      expect(gem_requires.paths).to eq(["optparse"])
    end

    it "lists a path an executable with a versioned ruby shebang requires" do
      write_source("exe/my_gem", %(#!/usr/bin/env ruby3.4\nrequire "optparse"\n))
      expect(gem_requires.paths).to eq(["optparse"])
    end

    it "lists a path an executable with a jruby shebang requires" do
      write_source("exe/my_gem", %(#!/usr/bin/env jruby\nrequire "optparse"\n))
      expect(gem_requires.paths).to eq(["optparse"])
    end

    it "skips a file in lib/ that is not Ruby" do
      write_source("lib/my_gem/template.erb", %(<%= name %>\n))
      expect(paths_for(%(require "json"\n))).to eq(["json"])
    end

    it "skips a file the exclude globs match" do
      requires = described_class.new(root, exclude: ["lib/my_gem/templates/**/*.rb"])
      write_source("lib/my_gem/templates/migration.rb", %(<%= name %>\nrequire "socket"\n))
      write_source("lib/my_gem.rb", %(require "json"\n))
      expect(requires.paths).to eq(["json"])
    end

    it "skips a file one exclude glob, given as a string, matches" do
      requires = described_class.new(root, exclude: "lib/my_gem/templates/**/*.rb")
      write_source("lib/my_gem/templates/migration.rb", %(<%= name %>\nrequire "socket"\n))
      write_source("lib/my_gem.rb", %(require "json"\n))
      expect(requires.paths).to eq(["json"])
    end

    context "with a brace glob in exclude" do
      subject(:gem_requires) { described_class.new(root, exclude: ["lib/my_gem/{templates,generators}/**/*.rb"]) }

      before do
        write_source("lib/my_gem/templates/a.rb", %(require "socket"\n))
        write_source("lib/my_gem/generators/b.rb", %(require "socket"\n))
      end

      it "skips the files each alternative matches" do
        expect(paths_for(%(require "json"\n))).to eq(["json"])
      end
    end

    it "leaves out code outside lib/ and exe/" do
      write_source("spec/my_gem_spec.rb", %(require "json"\n))
      expect(gem_requires.paths).to be_empty
    end
  end
end
