require "spec_helper"

RSpec.describe Gempilot::StdlibRequires do
  subject(:stdlib_requires) { described_class.new(root, stdlib: Gempilot::RBSStdlib.new.names) }

  let(:root) { Pathname(Dir.mktmpdir("stdlib_requires_spec")) }

  def write_source(path, source)
    file = root / path
    file.dirname.mkpath
    file.write(source)
  end

  def names_for(source)
    write_source("lib/my_gem.rb", source)
    stdlib_requires.names
  end

  after { FileUtils.rm_r(root) }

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

    it "lists each library once" do
      write_source("lib/my_gem/parser.rb", %(require "json"\n))
      expect(names_for(%(require "json"\n))).to eq(["json"])
    end

    it "lists a library an executable requires" do
      write_source("exe/my_gem", %(#!/usr/bin/env ruby\nrequire "optparse"\n))
      expect(stdlib_requires.names).to eq(["optparse"])
    end

    it "lists nothing for a shell script executable" do
      write_source("exe/my_gem", %(#!/bin/sh\necho hi\n))
      expect(stdlib_requires.names).to be_empty
    end

    it "leaves out code outside lib/ and exe/" do
      write_source("spec/my_gem_spec.rb", %(require "json"\n))
      expect(stdlib_requires.names).to be_empty
    end
  end
end
