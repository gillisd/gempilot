require "spec_helper"

RSpec.describe Gempilot::RBSCollection::Entry do
  subject(:entry) { described_class.new({ "name" => "json", "ignore" => true }) }

  describe ".named" do
    subject(:named) { described_class.named("json") }

    it "makes an entry that gives only the name" do
      expect(named.settings).to eq("name" => "json")
    end

    it "makes a plain entry" do
      expect(named).to be_plain
    end
  end

  describe "#name" do
    it "is the name the entry gives" do
      expect(entry.name).to eq("json")
    end
  end

  describe "#plain?" do
    it "is false for an entry with a setting besides its name" do
      expect(entry).not_to be_plain
    end

    it "is false for an entry that sets ignore to false" do
      expect(described_class.new({ "name" => "erb", "ignore" => false })).not_to be_plain
    end

    it "is false for an entry that pins a version" do
      expect(described_class.new({ "name" => "erb", "version" => "4.0" })).not_to be_plain
    end

    it "is false for an entry that names its source" do
      expect(described_class.new({ "name" => "erb", "source" => { "type" => "stdlib" } })).not_to be_plain
    end

    it "is false for an entry whose name is null" do
      expect(described_class.new({ "name" => nil })).not_to be_plain
    end

    it "is false for an entry whose name is not a string" do
      expect(described_class.new({ "name" => 123 })).not_to be_plain
    end
  end

  describe "#==" do
    it "is true for an entry with the same settings" do
      expect(described_class.named("erb")).to eq(described_class.new({ "name" => "erb" }))
    end
  end

  describe "#settings" do
    let(:settings) { { "name" => "erb", "source" => { "type" => "stdlib" } } }

    it "is frozen all the way down" do
      expect(described_class.new(settings).settings["source"]).to be_frozen
    end

    it "leaves the hash it was given unfrozen" do
      described_class.new(settings)
      expect(settings["source"]).not_to be_frozen
    end
  end
end
