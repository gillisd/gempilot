require "spec_helper"

RSpec.describe Gempilot::RBSCollection::Document do
  subject(:document) { described_class.new(file) }

  let(:dir) { Pathname(Dir.mktmpdir("document_spec")) }
  let(:file) { dir / "rbs_collection.yaml" }

  after { FileUtils.rm_r(dir) }

  describe "#[]" do
    it "reads a setting" do
      file.write("path: .gem_rbs_collection\n")
      expect(document["path"]).to eq(".gem_rbs_collection")
    end

    it "reads a symbol, as rbs does" do
      file.write("path: :collection\n")
      expect(document["path"]).to eq(:collection)
    end

    it "reads a file with a key that is not a string, as rbs does" do
      file.write("? [a, b]\n: 1\npath: .gem_rbs_collection\n")
      expect(document["path"]).to eq(".gem_rbs_collection")
    end

    it "raises for an empty file, saying how to get a fresh one" do
      file.write("")
      expect { document["path"] }.to raise_error(
        Gempilot::RBSCollection::Invalid,
        "#{file}: the file is empty: delete it so rbs collection init writes a fresh one, got nil",
      )
    end

    it "raises for a file that holds null" do
      file.write("--- null\n")
      expect { document["path"] }.to raise_error(
        Gempilot::RBSCollection::Invalid, a_string_ending_with("writes a fresh one, got nil")
      )
    end

    it "raises for a file that holds false" do
      file.write("--- false\n")
      expect { document["path"] }.to raise_error(
        Gempilot::RBSCollection::Invalid, a_string_ending_with("writes a fresh one, got false")
      )
    end

    it "raises for a file that is a list" do
      file.write("- name: json\n")
      expect { document["path"] }.to raise_error(
        Gempilot::RBSCollection::Invalid, %(#{file}: the file must be a map of settings, got [{"name" => "json"}])
      )
    end

    it "raises for a file with a second YAML document" do
      file.write("gems: []\n---\nfoo: 1\n")
      expect { document["path"] }.to raise_error(
        Gempilot::RBSCollection::Invalid, "#{file}: the file must hold one YAML document, got 2"
      )
    end

    it "raises for a setting given twice" do
      file.write("gems:\n- name: steep\ngems:\n- name: erb\n")
      expect { document["path"] }.to raise_error(
        Gempilot::RBSCollection::Invalid, %(#{file}: each setting must appear once, got ["gems"])
      )
    end
  end

  describe "#write" do
    before { file.write("path: .gem_rbs_collection\ngems: []\n") }

    it "replaces the settings it is given and keeps the others" do
      document.write("gems" => [{ "name" => "json" }])
      expect(YAML.load_file(file)).to eq("path" => ".gem_rbs_collection", "gems" => [{ "name" => "json" }])
    end
  end

  describe "#name" do
    it "is the file's name without its directory" do
      expect(document.name).to eq("rbs_collection.yaml")
    end
  end

  describe "#refuse" do
    it "raises naming the file, the problem and the value" do
      expect { document.refuse("the value must be small", 1000) }.to raise_error(
        Gempilot::RBSCollection::Invalid, "#{file}: the value must be small, got 1000"
      )
    end
  end
end
