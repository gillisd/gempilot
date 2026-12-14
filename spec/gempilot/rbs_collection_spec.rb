require "spec_helper"

RSpec.describe Gempilot::RBSCollection, :tmpdir do
  include FileHelpers

  subject(:collection) { described_class.new(file) }

  let(:file) { Pathname("rbs_collection.yaml") }
  let(:tsort) { { "name" => "tsort", "ignore" => true, "source" => { "type" => "stdlib" } } }
  let(:listing) do
    <<~YAML
      # Keep this comment
      path: .gem_rbs_collection
      gems:
        - name: erb
        - name: tsort
          ignore: true
          source:
            type: stdlib
    YAML
  end

  before { file.write(listing) }

  describe "#each" do
    it "yields each entry of the gems list" do
      expect(collection.map(&:settings)).to eq([{ "name" => "erb" }, tsort])
    end

    it "returns the collection" do
      expect(collection.each { nil }).to be(collection)
    end

    it "gives an enumerator without a block" do
      expect(collection.each).to be_an(Enumerator)
    end
  end

  describe "#entries" do
    it "lists the entries without handing out the collection's own list" do
      collection.entries.clear
      expect(collection.names).to eq(%w[erb tsort])
    end
  end

  describe "#names" do
    it "lists the entries' names in order" do
      expect(collection.names).to eq(%w[erb tsort])
    end
  end

  describe "#add" do
    it "adds a plain entry after the others" do
      collection.add("json")
      expect(collection.map(&:settings).last).to eq("name" => "json")
    end

    it "returns the collection" do
      expect(collection.add("json")).to be(collection)
    end

    it "leaves the file as it is" do
      expect { collection.add("json") }.not_to(change { read(file) })
    end
  end

  describe "#delete" do
    it "removes the entry" do
      collection.delete(collection.first)
      expect(collection.names).to eq(["tsort"])
    end

    it "removes an equal entry that is not first" do
      collection.delete(described_class::Entry.new(tsort))
      expect(collection.names).to eq(["erb"])
    end

    it "returns the collection" do
      expect(collection.delete(collection.first)).to be(collection)
    end
  end

  describe "#delete_repeats" do
    before { file.write("gems:\n  - name: json\n  - name: erb\n  - name: json\n  - name: json\n") }

    it "keeps the first listing of the entry and removes the rest" do
      collection.delete_repeats(described_class::Entry.named("json"))
      expect(collection.names).to eq(%w[json erb])
    end

    it "returns the collection" do
      expect(collection.delete_repeats(described_class::Entry.named("json"))).to be(collection)
    end

    it "changes nothing for an entry the list does not hold" do
      expect { collection.delete_repeats(described_class::Entry.named("socket")) }.not_to(change { collection.names })
    end
  end

  describe "#save" do
    it "leaves an unchanged file as it is" do
      expect { collection.save }.not_to(change { read(file) })
    end

    it "leaves the file as it is after deleting an entry the list does not hold" do
      expect do
        collection.delete(described_class::Entry.named("json"))
        collection.save
      end.not_to(change { read(file) })
    end

    it "returns the collection" do
      expect(collection.save).to be(collection)
    end

    context "when the list changed" do
      before do
        collection.add("json")
        collection.save
      end

      it "writes every setting of the entries it keeps, beside the file's other settings" do
        expect(YAML.load_file(file)).to eq(
          "path" => ".gem_rbs_collection",
          "gems" => [{ "name" => "erb" }, tsort, { "name" => "json" }],
        )
      end

      it "adds the entry after the others, keeping the file's comment and lines" do
        expect(read(file)).to eq("#{listing}  - name: json\n")
      end
    end
  end

  describe "#to_s" do
    it "is the file's name" do
      expect(collection.to_s).to eq("rbs_collection.yaml")
    end
  end

  describe "#inspect" do
    it "names the class and the file" do
      expect(collection.inspect).to eq("#<Gempilot::RBSCollection rbs_collection.yaml>")
    end
  end

  context "when the gems list is null" do
    before { file.write("path: .gem_rbs_collection\ngems:\n") }

    it "has no entries" do
      expect(collection.names).to be_empty
    end
  end

  context "when the file has no gems list" do
    before { file.write("path: .gem_rbs_collection\n") }

    it "has no entries" do
      expect(collection.names).to be_empty
    end
  end
end
