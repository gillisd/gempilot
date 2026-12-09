require "spec_helper"

RSpec.describe Gempilot::RBSCollection do
  include FileHelpers

  subject(:collection) { described_class.new(file) }

  let(:dir) { Pathname(Dir.mktmpdir("rbs_collection_spec")) }
  let(:file) { dir / "rbs_collection.yaml" }
  let(:stdlib) { Gempilot::RBSStdlib.new }

  def sync(required = ["json"])
    collection.sync_stdlib(required, stdlib:)
  end

  after { FileUtils.rm_r(dir) }

  describe "#sync_stdlib" do
    it "raises for an empty file, saying how to get a fresh one" do
      file.write("")
      expect { sync }.to raise_error(
        described_class::Invalid,
        "#{file}: the file is empty: delete it so rbs collection init writes a fresh one, got nil",
      )
    end

    it "raises for a file that holds null" do
      file.write("--- null\n")
      expect { sync }.to raise_error(described_class::Invalid, a_string_ending_with("writes a fresh one, got nil"))
    end

    it "raises for a file that holds false" do
      file.write("--- false\n")
      expect { sync }.to raise_error(described_class::Invalid, a_string_ending_with("writes a fresh one, got false"))
    end

    it "raises for a file with a second YAML document" do
      file.write("gems: []\n---\nfoo: 1\n")
      expect { sync }.to raise_error(described_class::Invalid, "#{file}: the file must hold one YAML document, got 2")
    end

    it "raises for a setting given twice" do
      file.write("gems:\n- name: steep\ngems:\n- name: erb\n")
      expect { sync }.to raise_error(described_class::Invalid, %(#{file}: each setting must appear once, got ["gems"]))
    end

    it "accepts a key that is not a string, as rbs does" do
      file.write("? [a, b]\n: 1\ngems: []\n")
      expect(sync).to eq([["json"], []])
    end

    it "accepts a symbol value, as rbs does" do
      file.write("path: :collection\ngems: []\n")
      sync
      expect(YAML.load_file(file, permitted_classes: [Symbol])).to include("path" => :collection)
    end

    it "keeps an entry for a retired library that carries its own settings" do
      file.write("gems:\n  - name: logger\n    ignore: true\n")
      expect(sync([])).to eq([[], []])
    end

    it "leaves the file alone when it keeps a retired library's entry" do
      file.write("gems:\n  - name: logger\n    ignore: true\n")
      expect { sync([]) }.not_to(change { read(file) })
    end

    it "adds several libraries in the order given" do
      file.write("gems: []\n")
      sync(%w[io-console json socket])
      expect(YAML.load_file(file)["gems"].map { it["name"] }).to eq(%w[io-console json socket])
    end

    it "returns what it added and removed" do
      file.write("gems:\n  - name: erb\n")
      expect(sync).to eq([["json"], ["erb"]])
    end
  end
end
