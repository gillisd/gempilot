require "spec_helper"

RSpec.describe Gempilot::RBSCollection::Removal do
  subject(:removal) { described_class.new(collection, collection.first, "nothing requires it") }

  let(:dir) { Pathname(Dir.mktmpdir("removal_spec")) }
  let(:collection) { Gempilot::RBSCollection.new(dir / "rbs_collection.yaml") }

  before { (dir / "rbs_collection.yaml").write("gems:\n  - name: erb\n  - name: json\n") }

  after { FileUtils.rm_r(dir) }

  describe "#apply" do
    it "removes the entry from the collection" do
      removal.apply
      expect(collection.names).to eq(["json"])
    end
  end

  describe "#to_s" do
    it "says what it removes from which file, and why" do
      expect(removal.to_s).to eq("Removed erb from rbs_collection.yaml: nothing requires it")
    end
  end
end
