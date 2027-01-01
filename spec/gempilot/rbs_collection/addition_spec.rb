require "spec_helper"

RSpec.describe Gempilot::RBSCollection::Addition, :tmpdir do
  subject(:addition) { described_class.new(collection, "json") }

  let(:collection) { Gempilot::RBSCollection.new("rbs_collection.yaml") }

  before { Pathname("rbs_collection.yaml").write("gems:\n  - name: erb\n") }

  describe "#apply" do
    it "adds the library to the collection" do
      addition.apply
      expect(collection.names).to eq(%w[erb json])
    end
  end

  describe "#to_s" do
    it "says what it adds to which file" do
      expect(addition.to_s).to eq("Added json to rbs_collection.yaml")
    end
  end

  describe "#==" do
    it "is a different change from an equal-looking one" do
      expect(addition).not_to eq(described_class.new(collection, "json"))
    end
  end
end
