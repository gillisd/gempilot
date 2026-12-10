require "spec_helper"

RSpec.describe Gempilot::RBSCollection::Removal, :tmpdir do
  subject(:removal) { described_class.new(collection, collection.to_a.last, "nothing requires it") }

  let(:collection) { Gempilot::RBSCollection.new("rbs_collection.yaml") }

  before { Pathname("rbs_collection.yaml").write("gems:\n  - name: erb\n  - name: json\n") }

  describe "#apply" do
    it "removes the entry from the collection" do
      removal.apply
      expect(collection.names).to eq(["erb"])
    end
  end

  describe "#to_s" do
    it "says what it removes from which file, and why" do
      expect(removal.to_s).to eq("Removed json from rbs_collection.yaml: nothing requires it")
    end
  end

  describe "#==" do
    it "is a different change from an equal-looking one" do
      expect(removal).not_to eq(described_class.new(collection, collection.to_a.last, "nothing requires it"))
    end
  end
end
