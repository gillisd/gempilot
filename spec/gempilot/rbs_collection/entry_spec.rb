require "spec_helper"

RSpec.describe Gempilot::RBSCollection::Entry do
  subject(:entry) { described_class.new("name" => "json", "ignore" => true) }

  describe ".named" do
    it "makes a plain entry" do
      expect(described_class.named("json")).to be_plain
    end

    it "gives the entry the name" do
      expect(described_class.named("json").name).to eq("json")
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
  end

  describe "#to_h" do
    it "is the entry's settings" do
      expect(entry.to_h).to eq("name" => "json", "ignore" => true)
    end
  end
end
