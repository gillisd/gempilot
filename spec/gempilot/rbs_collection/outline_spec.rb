require "spec_helper"

RSpec.describe Gempilot::RBSCollection::Outline do
  subject(:outline) do
    described_class.new(text, filename: "rbs_collection.yaml") { YAML.safe_load(it, permitted_classes: [Symbol]) }
  end

  it "needs a block that loads YAML" do
    expect { described_class.new("a: 1\n", filename: "rbs_collection.yaml") }.to raise_error(ArgumentError)
  end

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
    def repeated_keys = outline.repeated_keys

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

    context "with a merged map that gives a key the map gave before it" do
      let(:text) { "gems:\n- name: steep\n<<: {gems: [{name: erb}]}\n" }

      it "lists it, since the merge overrides it" do
        expect(repeated_keys).to eq(["gems"])
      end
    end

    context "with two merged maps that give the same key" do
      let(:text) { "<<: {gems: [{name: a}]}\n<<: {gems: [{name: b}]}\n" }

      it "lists it" do
        expect(repeated_keys).to eq(["gems"])
      end
    end

    context "with a merged map and a later key that repeats it" do
      let(:text) { "<<: {gems: [{name: a}]}\ngems: [{name: b}]\n" }

      it "lists it" do
        expect(repeated_keys).to eq(["gems"])
      end
    end

    context "with a merged list of maps that give the same key" do
      let(:text) { "<<: [{gems: [{name: a}]}, {gems: [{name: b}]}]\n" }

      it "lists it" do
        expect(repeated_keys).to eq(["gems"])
      end
    end

    context "with a symbol key spelled <<, given twice" do
      let(:text) { %(? !ruby/symbol "<<"\n: {path: x}\n? !ruby/symbol "<<"\n: {sources: []}\n) }

      it "lists it, since Psych merges only the string <<" do
        expect(repeated_keys).to eq([:<<])
      end
    end

    context "with << given twice with a tagged list Psych does not merge" do
      let(:text) { "<<: !!omap [{a: 1}]\n<<: !!omap [{a: 2}]\n" }

      it "lists it" do
        expect(repeated_keys).to eq(["<<"])
      end
    end

    context "with a key spelled << whose value is not a map, given twice" do
      let(:text) { "<<: 1\n<<: 2\n" }

      it "lists it" do
        expect(repeated_keys).to eq(["<<"])
      end
    end

    context "with << tagged as a string, given twice" do
      let(:text) { "!!str <<: {a: 1}\n!!str <<: {b: 2}\n" }

      it "lists it, since Psych merges no string-tagged <<" do
        expect(repeated_keys).to eq(["<<"])
      end
    end

    context "with << holding a list with an item that is not a map, given twice" do
      let(:text) { "<<: [1]\n<<: [2]\n" }

      it "lists it, since Psych merges only lists of maps" do
        expect(repeated_keys).to eq(["<<"])
      end
    end

    context "with a merged map that itself merges a key the outer map repeats" do
      let(:text) { "<<: {<<: {a: 1}}\na: 2\n" }

      it "lists it" do
        expect(repeated_keys).to eq(["a"])
      end
    end

    context "with a binary key that decodes to <<" do
      let(:text) { "!!binary PDw=: {a: 1}\na: 2\n" }

      it "treats it as a merge, as Psych does" do
        expect(repeated_keys).to eq(["a"])
      end
    end

    context "with a merged list holding an ordered map that repeats a later key" do
      let(:text) { "<<: [!!omap [{gems: [{name: lost}]}]]\ngems: [{name: kept}]\n" }

      it "lists it" do
        expect(repeated_keys).to eq(["gems"])
      end
    end

    context "with << holding an empty ordered map, given twice" do
      let(:text) { "<<: !!omap []\n<<: !!omap []\ngems: []\n" }

      it "has none, since Psych merges nothing from either" do
        expect(repeated_keys).to be_empty
      end
    end

    context "with << holding a map tagged as a string, given twice" do
      let(:text) { "<<: !!str {str: a}\n<<: !!str {str: b}\n" }

      it "lists it, since Psych loads each as a string, not a map to merge" do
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

  describe "#ordered_map_tags" do
    context "with an ordered map" do
      let(:text) { "x: !!omap [{a: 1}]\n" }

      it "lists its tag" do
        expect(outline.ordered_map_tags).to eq(["tag:yaml.org,2002:omap"])
      end
    end

    context "with an ordered map under the local tag" do
      let(:text) { "x: !omap [{a: 1}]\n" }

      it "lists its tag" do
        expect(outline.ordered_map_tags).to eq(["!omap"])
      end
    end

    context "with an ordered map nested in a gems entry" do
      let(:text) { "gems:\n  - name: json\n    x: [{y: !!omap [{a: 1}]}]\n" }

      it "lists its tag" do
        expect(outline.ordered_map_tags).to eq(["tag:yaml.org,2002:omap"])
      end
    end

    context "with a string tagged !!omap" do
      let(:text) { "x: !!omap foo\n" }

      it "has none, since Psych loads it as a string" do
        expect(outline.ordered_map_tags).to be_empty
      end
    end

    context "with no ordered map" do
      let(:text) { "gems: []\n" }

      it "has none" do
        expect(outline.ordered_map_tags).to be_empty
      end
    end
  end

  describe "#find_setting" do
    def value_of(setting) = setting.last.to_ruby

    context "with the setting" do
      let(:text) { "path: .gem_rbs_collection\ngems: [{name: json}]\n" }

      it "gives its key and value nodes" do
        expect(outline.find_setting("gems").map(&:to_ruby)).to eq(["gems", [{ "name" => "json" }]])
      end
    end

    context "with a key written another way that loads as the name" do
      let(:text) { "!!binary Z2Vtcw==: [{name: json}]\n" }

      it "finds it, as the key loads" do
        expect(value_of(outline.find_setting("gems"))).to eq([{ "name" => "json" }])
      end
    end

    context "with a symbol key spelled like the name" do
      let(:text) { "!ruby/symbol gems: []\n" }

      it "has none, since the key loads as a symbol" do
        expect(outline.find_setting("gems")).to be_nil
      end
    end

    context "with the name only inside a nested map" do
      let(:text) { "sources:\n  - gems: []\n" }

      it "has none" do
        expect(outline.find_setting("gems")).to be_nil
      end
    end

    context "with the setting brought in by a merge key" do
      let(:text) { "<<: {gems: []}\n" }

      it "has none, since the text gives no key of its own" do
        expect(outline.find_setting("gems")).to be_nil
      end
    end

    context "with a list at the top" do
      let(:text) { "- gems\n- []\n" }

      it "has none" do
        expect(outline.find_setting("gems")).to be_nil
      end
    end

    context "with no documents" do
      let(:text) { "" }

      it "has none" do
        expect(outline.find_setting("gems")).to be_nil
      end
    end
  end

  describe "#settings_column" do
    context "with settings at the margin" do
      let(:text) { "path: .gem_rbs_collection\n" }

      it "is 0" do
        expect(outline.settings_column).to eq(0)
      end
    end

    context "with the settings indented" do
      let(:text) { "# Keep this comment\n  path: .gem_rbs_collection\n" }

      it "is their column" do
        expect(outline.settings_column).to eq(2)
      end
    end

    context "with a byte order mark before the first setting" do
      let(:text) { "#{0xFEFF.chr(Encoding::UTF_8)}path: .gem_rbs_collection\n" }

      it "counts the mark as a column, as libyaml does" do
        expect(outline.settings_column).to eq(1)
      end
    end

    context "with an explicit key first" do
      let(:text) { "? path\n: .gem_rbs_collection\n" }

      it "is the column of its question mark" do
        expect(outline.settings_column).to eq(0)
      end
    end

    context "with a tag on the map, on a line of its own" do
      let(:text) { "!!map\n  path: .gem_rbs_collection\n" }

      it "is the column of the settings under it" do
        expect(outline.settings_column).to eq(2)
      end
    end

    context "with a tag on the map, and an explicit key first" do
      let(:text) { "--- !!map\n? path\n: .gem_rbs_collection\n" }

      it "is the column of the key's question mark" do
        expect(outline.settings_column).to eq(0)
      end
    end

    context "with an anchor on the map, on a line of its own" do
      let(:text) { "&settings\n  path: .gem_rbs_collection\n" }

      it "is the column of the settings under it" do
        expect(outline.settings_column).to eq(2)
      end
    end

    context "with a list at the top" do
      let(:text) { "- name: json\n" }

      it "is nil" do
        expect(outline.settings_column).to be_nil
      end
    end

    context "with no documents" do
      let(:text) { "" }

      it "is nil" do
        expect(outline.settings_column).to be_nil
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
