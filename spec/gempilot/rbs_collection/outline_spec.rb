require "spec_helper"

RSpec.describe Gempilot::RBSCollection::Outline do
  subject(:outline) { described_class.new(text, filename: "rbs_collection.yaml") }

  describe "#document_count" do
    context "with two documents" do
      let(:text) { "gems: []\n---\nfoo: 1\n" }

      it "counts both" do
        expect(outline.document_count).to eq(2)
      end
    end

    context "with one document that ends in ..." do
      let(:text) { "gems: []\n...\n" }

      it "counts one" do
        expect(outline.document_count).to eq(1)
      end
    end
  end

  describe "#repeated_keys" do
    def repeated_keys = outline.repeated_keys { YAML.safe_load(it) }

    context "with a top-level key given twice" do
      let(:text) { "gems:\n- name: steep\ngems:\n- name: erb\n" }

      it "lists it" do
        expect(repeated_keys).to eq(["gems"])
      end
    end

    context "with a list key given twice" do
      let(:text) { "? [a, b]\n: 1\n? [a, b]\n: 2\ngems: []\n" }

      it "lists it as it loads" do
        expect(repeated_keys).to eq([["a", "b"]])
      end
    end

    context "with a key repeated inside a gems entry" do
      let(:text) { "gems:\n  - name: erb\n    ignore: true\n    ignore: false\n" }

      it "lists it" do
        expect(repeated_keys).to eq(["ignore"])
      end
    end

    context "with a quoted key and a plain key that load differently" do
      let(:text) { %("1": a\n1: b\n) }

      it "has none" do
        expect(repeated_keys).to be_empty
      end
    end

    context "with a quoted key and a plain key that load the same" do
      let(:text) { "'gems': []\ngems: []\n" }

      it "lists it" do
        expect(repeated_keys).to eq(["gems"])
      end
    end

    context "with two merge keys in one map" do
      let(:text) { "a: 1\n<<: {b: 2}\n<<: {c: 3}\n" }

      it "has none, since each merges its map in" do
        expect(repeated_keys).to be_empty
      end
    end

    context "with a key spelled << whose value is not a map, given twice" do
      let(:text) { "<<: 1\n<<: 2\n" }

      it "lists it" do
        expect(repeated_keys).to eq(["<<"])
      end
    end

    context "with a list at the top" do
      let(:text) { "- name: json\n- name: json\n" }

      it "has none" do
        expect(repeated_keys).to be_empty
      end
    end

    context "with no documents" do
      let(:text) { "" }

      it "has none" do
        expect(repeated_keys).to be_empty
      end
    end
  end

  context "with text that is not YAML" do
    let(:text) { "gems: [\n" }

    it "raises naming the file" do
      expect { outline }.to raise_error(Psych::SyntaxError, a_string_including("rbs_collection.yaml"))
    end
  end
end
