require "spec_helper"

RSpec.describe Gempilot::RBSCollection::Addition do
  subject(:addition) { described_class.new(collection, "json") }

  let(:dir) { Pathname(Dir.mktmpdir("addition_spec")) }
  let(:collection) { Gempilot::RBSCollection.new(dir / "rbs_collection.yaml") }

  before { (dir / "rbs_collection.yaml").write("gems:\n  - name: erb\n") }

  after { FileUtils.rm_r(dir) }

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
end
