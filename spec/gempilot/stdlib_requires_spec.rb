require "spec_helper"

RSpec.describe Gempilot::StdlibRequires, :tmpdir do
  subject(:stdlib_requires) { described_class.new(root, stdlib: Gempilot::RBSStdlib.new) }

  let(:root) { Pathname.pwd }

  def write_source(path, source)
    file = root / path
    file.dirname.mkpath
    file.write(source)
  end

  def names_for(source)
    write_source("lib/my_gem.rb", source)
    stdlib_requires.names
  end

  describe "#to_s" do
    it "names the folders it reads" do
      expect(stdlib_requires.to_s).to eq("lib/ or exe/")
    end

    it "says it skips the files stdlib_exclude matches" do
      expect(described_class.new(root, stdlib: [], exclude: ["lib/my_gem/templates/**/*.rb"]).to_s)
        .to eq("lib/ or exe/ outside stdlib_exclude")
    end
  end

  describe "#names" do
    it "lists a library lib/ requires" do
      expect(names_for(%(require "json"\n))).to eq(["json"])
    end

    it "names the library a nested require path belongs to" do
      expect(names_for(%(require "json/add/core"\n))).to eq(["json"])
    end

    it "names io/console as io-console" do
      expect(names_for(%(require "io/console"\n))).to eq(["io-console"])
    end

    it "names net/http as net-http" do
      expect(names_for(%(require "net/http"\n))).to eq(["net-http"])
    end

    it "names a nested path with no default gem by its first segment" do
      expect(names_for(%(require "digest/sha2"\n))).to eq(["digest"])
    end

    it "leaves out net/smtp, a bundled gem that left stdlib" do
      expect(names_for(%(require "net/smtp"\n))).to be_empty
    end

    it "leaves out logger, a bundled gem that left stdlib" do
      expect(names_for(%(require "logger"\n))).to be_empty
    end

    it "names yaml, a default gem, as yaml" do
      expect(names_for(%(require "yaml"\n))).to eq(["yaml"])
    end

    it "names random/formatter as random-formatter" do
      expect(names_for(%(require "random/formatter"\n))).to eq(["random-formatter"])
    end

    it "leaves out bigdecimal/math, whose rbs library is deprecated" do
      expect(names_for(%(require "bigdecimal/math"\n))).to be_empty
    end

    it "names cgi/escape as cgi-escape" do
      expect(names_for(%(require "cgi/escape"\n))).to eq(["cgi-escape"])
    end

    it "lists stdlib that is not a default gem" do
      expect(names_for(%(require "socket"\n))).to eq(["socket"])
    end

    it "leaves out a default gem rbs ships no signatures for" do
      expect(names_for(%(require "English"\nrequire "ruby2_keywords"\n))).to be_empty
    end

    it "leaves out a gem that does not ship with Ruby" do
      expect(names_for(%(require "rake"\n))).to be_empty
    end

    it "leaves out require_relative" do
      expect(names_for(%(require_relative "json"\n))).to be_empty
    end

    it "leaves out a require whose path is computed" do
      expect(names_for(%(name = "json"\nrequire name\n))).to be_empty
    end

    it "lists a require inside a method" do
      expect(names_for(%(def load! = require("json")\n))).to eq(["json"])
    end

    it "lists a require behind a condition" do
      expect(names_for(%(require "json" if ENV["X"]\n))).to eq(["json"])
    end

    it "lists a require guarded by rescue" do
      expect(names_for(%(begin\n  require "socket"\nrescue LoadError\nend\n))).to eq(["socket"])
    end

    it "sorts the libraries" do
      source = %(require "socket"\nrequire "json"\nrequire "io/console"\n)
      expect(names_for(source)).to eq(%w[io-console json socket])
    end

    it "lists a library only a nested file requires" do
      write_source("lib/my_gem/parser.rb", %(require "socket"\n))
      expect(names_for(%(require "json"\n))).to eq(%w[json socket])
    end

    it "uses the stdlib list it is given" do
      requires = described_class.new(root, stdlib: ["json"])
      write_source("lib/my_gem.rb", %(require "json"\nrequire "socket"\n))
      expect(requires.names).to eq(["json"])
    end

    it "skips a directory whose name ends in .rb" do
      (root / "lib/my_gem/types.rb").mkpath
      expect(names_for(%(require "json"\n))).to eq(["json"])
    end

    context "when a file in lib/ cannot be parsed" do
      let(:broken) { %(MSG = "it's broken\nrequire "json"\n) }
      let(:line) { broken.lines.index { it.start_with?("require") } + 1 }

      before { write_source("lib/my_gem/broken.rb", broken) }

      it "raises naming the file, the line and the problem" do
        expect { stdlib_requires.names }.to raise_error(
          Gempilot::StdlibRequires::ParseError,
          "lib/my_gem/broken.rb:#{line}: unexpected local variable or method, expecting end-of-input",
        )
      end
    end

    it "lists each library once" do
      write_source("lib/my_gem/parser.rb", %(require "json"\n))
      expect(names_for(%(require "json"\n))).to eq(["json"])
    end

    it "lists a library an executable requires" do
      write_source("exe/my_gem", %(#!/usr/bin/env ruby\nrequire "optparse"\n))
      expect(stdlib_requires.names).to eq(["optparse"])
    end

    it "skips a shell script executable" do
      write_source("exe/my_gem", %(#!/bin/sh\nif [ -z "$X" ]; then echo hi; fi\n))
      expect(stdlib_requires.names).to be_empty
    end

    it "skips a binary executable" do
      write_source("exe/my_gem", [0x7F, *"ELF".bytes, 2, 1, 1, 0].pack("C*"))
      expect(stdlib_requires.names).to be_empty
    end

    it "skips a directory inside exe/" do
      write_source("exe/my_gem", %(#!/usr/bin/env ruby\nrequire "optparse"\n))
      (root / "exe/support").mkpath
      expect(stdlib_requires.names).to eq(["optparse"])
    end

    it "lists a library a .rake file in lib/ requires" do
      write_source("lib/my_gem/tasks/release.rake", %(require "socket"\n))
      expect(names_for(%(require "json"\n))).to eq(%w[json socket])
    end

    it "lists a library an executable with a direct ruby shebang requires" do
      write_source("exe/my_gem", %(#!/usr/bin/ruby -w\nrequire "optparse"\n))
      expect(stdlib_requires.names).to eq(["optparse"])
    end

    it "lists a library an executable with a versioned ruby shebang requires" do
      write_source("exe/my_gem", %(#!/usr/bin/env ruby3.4\nrequire "optparse"\n))
      expect(stdlib_requires.names).to eq(["optparse"])
    end

    it "lists a library an executable with a jruby shebang requires" do
      write_source("exe/my_gem", %(#!/usr/bin/env jruby\nrequire "optparse"\n))
      expect(stdlib_requires.names).to eq(["optparse"])
    end

    it "skips a file in lib/ that is not Ruby" do
      write_source("lib/my_gem/template.erb", %(<%= name %>\n))
      expect(names_for(%(require "json"\n))).to eq(["json"])
    end

    it "skips a file the exclude globs match" do
      requires = described_class.new(root, stdlib: Gempilot::RBSStdlib.new, exclude: ["lib/my_gem/templates/**/*.rb"])
      write_source("lib/my_gem/templates/migration.rb", %(<%= name %>\nrequire "socket"\n))
      write_source("lib/my_gem.rb", %(require "json"\n))
      expect(requires.names).to eq(["json"])
    end

    context "with a brace glob in exclude" do
      subject(:stdlib_requires) do
        described_class.new(
          root,
          stdlib: Gempilot::RBSStdlib.new,
          exclude: ["lib/my_gem/{templates,generators}/**/*.rb"],
        )
      end

      before do
        write_source("lib/my_gem/templates/a.rb", %(require "socket"\n))
        write_source("lib/my_gem/generators/b.rb", %(require "socket"\n))
      end

      it "skips the files each alternative matches" do
        expect(names_for(%(require "json"\n))).to eq(["json"])
      end
    end

    it "names net/https as net-http, which only RubyGems knows" do
      expect(names_for(%(require "net/https"\n))).to eq(["net-http"])
    end

    it "names optionparser as optparse, which only RubyGems knows" do
      expect(names_for(%(require "optionparser"\n))).to eq(["optparse"])
    end

    it "leaves out code outside lib/ and exe/" do
      write_source("spec/my_gem_spec.rb", %(require "json"\n))
      expect(stdlib_requires.names).to be_empty
    end
  end
end
