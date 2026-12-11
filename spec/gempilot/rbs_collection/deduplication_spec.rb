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
    it "says how many repeats of the entry it removes from which file" do
      expect(deduplication.to_s).to eq("Removed 1 repeated json entry from rbs_collection.yaml")
    end

    it "says the same after it applies" do
      deduplication.apply
      expect(deduplication.to_s).to eq("Removed 1 repeated json entry from rbs_collection.yaml")
    end

    context "when the entry repeats more than once" do
      before { Pathname("rbs_collection.yaml").write("gems:\n  - name: json\n  - name: json\n  - name: json\n") }

      it "counts the repeats" do
        expect(deduplication.to_s).to eq("Removed 2 repeated json entries from rbs_collection.yaml")
      end
    end
  end

  describe "#==" do
    it "is a different change from an equal-looking one" do
      expect(deduplication).not_to eq(described_class.new(collection, collection.first))
    end
  end
end
