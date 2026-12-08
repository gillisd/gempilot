require "spec_helper"

RSpec.describe Gempilot::StdlibRequires do
  subject(:stdlib_requires) { described_class.new(root) }

  let(:root) { Pathname(Dir.mktmpdir("stdlib_requires_spec")) }

  def write_source(path, source)
    file = root / path
    file.dirname.mkpath
    file.write(source)
  end

  after { FileUtils.rm_r(root) }

  describe "#names" do
    it "lists a default gem lib/ requires" do
      write_source("lib/my_gem.rb", %(require "json"\n))
      expect(stdlib_requires.names).to eq(["json"])
    end

    it "lists a default gem an executable requires" do
      write_source("exe/my_gem", %(#!/usr/bin/env ruby\nrequire "optparse"\n))
      expect(stdlib_requires.names).to eq(["optparse"])
    end

    it "names the gem a nested require path belongs to" do
      write_source("lib/my_gem.rb", %(require "json/add/core"\n))
      expect(stdlib_requires.names).to eq(["json"])
    end

    it "lists each default gem once" do
      write_source("lib/my_gem.rb", %(require "json"\n))
      write_source("lib/my_gem/parser.rb", %(require "json"\n))
      expect(stdlib_requires.names).to eq(["json"])
    end

    it "leaves out a gem that does not ship with Ruby" do
      write_source("lib/my_gem.rb", %(require "rake"\n))
      expect(stdlib_requires.names).to be_empty
    end

    it "leaves out require_relative" do
      write_source("lib/my_gem.rb", %(require_relative "json"\n))
      expect(stdlib_requires.names).to be_empty
    end

    it "leaves out a require whose path is computed" do
      write_source("lib/my_gem.rb", %(name = "json"\nrequire name\n))
      expect(stdlib_requires.names).to be_empty
    end

    it "leaves out code outside lib/ and exe/" do
      write_source("spec/my_gem_spec.rb", %(require "json"\n))
      expect(stdlib_requires.names).to be_empty
    end
  end
end
