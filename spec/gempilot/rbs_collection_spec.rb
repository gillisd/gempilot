require "spec_helper"

RSpec.describe Gempilot::RBSCollection do
  include FileHelpers

  subject(:collection) { described_class.new(file) }

  let(:dir) { Pathname(Dir.mktmpdir("rbs_collection_spec")) }
  let(:file) { dir / "rbs_collection.yaml" }

  before { file.write("path: .gem_rbs_collection\ngems:\n  - name: erb\n  - name: tsort\n    ignore: true\n") }

  after { FileUtils.rm_r(dir) }

  describe "#each" do
    it "yields each entry of the gems list" do
      expect(collection.map(&:to_h)).to eq([{ "name" => "erb" }, { "name" => "tsort", "ignore" => true }])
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
      expect(collection.map(&:to_h).last).to eq("name" => "json")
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
  end

  describe "#save" do
    before do
      collection.add("json")
      collection.save
    end

    it "writes the gems list beside the file's other settings" do
      expect(YAML.load_file(file)).to eq(
        "path" => ".gem_rbs_collection",
        "gems" => [{ "name" => "erb" }, { "name" => "tsort", "ignore" => true }, { "name" => "json" }],
      )
    end
  end

  describe "#to_s" do
    it "is the file's name" do
      expect(collection.to_s).to eq("rbs_collection.yaml")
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

  context "when the gems list is not a list" do
    before { file.write("gems: json\n") }

    it "raises naming the file and the value" do
      expect { collection.names }.to raise_error(
        described_class::Invalid, %(#{file}: "gems" must be a list of entries like "- name: json", got "json")
      )
    end
  end

  context "when a gems entry is not a map" do
    before { file.write("gems:\n  - json\n") }

    it "raises naming the file and the entry" do
      expect { collection.names }.to raise_error(
        described_class::Invalid, %(#{file}: each "gems" entry must be a map like "name: json", got "json")
      )
    end
  end
end
