require "spec_helper"

RSpec.describe Gempilot::RBSCollection::Deduplication, :tmpdir do
  subject(:deduplication) { described_class.new(collection, collection.first) }

  let(:collection) { Gempilot::RBSCollection.new("rbs_collection.yaml") }

  before { Pathname("rbs_collection.yaml").write("gems:\n  - name: json\n  - name: erb\n  - name: json\n") }

  describe "#apply" do
    it "lists the entry once, where it first appears" do
      deduplication.apply
      expect(collection.names).to eq(%w[json erb])
    end
  end

  describe "#to_s" do
    it "says what it listed once in which file, and how often it was listed" do
      expect(deduplication.to_s).to eq("Listed json once in rbs_collection.yaml: it was listed 2 times")
    end

    it "says how often it was listed after it applies" do
      deduplication.apply
      expect(deduplication.to_s).to eq("Listed json once in rbs_collection.yaml: it was listed 2 times")
    end
  end

  describe "#==" do
    it "is a different change from an equal-looking one" do
      expect(deduplication).not_to eq(described_class.new(collection, collection.first))
    end
  end
end
