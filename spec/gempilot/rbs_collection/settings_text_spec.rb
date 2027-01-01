require "spec_helper"

RSpec.describe Gempilot::RBSCollection::SettingsText do
  subject(:settings_text) { described_class.new(text, filename: "config/rbs_collection.yaml") }

  let(:text) { "# Keep this comment\npath: .gem_rbs_collection\ngems:\n  - name: erb\n" }
  let(:erb) { { "name" => "erb" } }
  let(:json) { { "name" => "json" } }

  def bom = 0xFEFF.chr(Encoding::UTF_8)

  describe "#gems" do
    it "lists the entries" do
      expect(settings_text.gems).to eq([erb])
    end

    context "with a gems list that is not a list" do
      let(:text) { "gems: json\n" }

      it "raises naming the file it was given" do
        expect { settings_text.gems }.to raise_error(
          Gempilot::RBSCollection::Invalid, a_string_starting_with("config/rbs_collection.yaml: ")
        )
      end
    end

    context "with a byte order mark before a first line that holds a key, under a Psych it cuts off",
            unless: PsychBehavior.reads_marked_text_whole? do
      let(:text) { "#{bom}gems:\n  - name: erb\npath: .gem_rbs_collection\n" }
      let(:message) do
        "config/rbs_collection.yaml: the file starts with a byte order mark, which makes rbs read only part " \
          "of it: remove the mark, got #{bom.inspect}"
      end

      it "raises, saying to remove the mark" do
        expect { settings_text.gems }.to raise_error(Gempilot::RBSCollection::Invalid, message)
      end

      it "raises the same when asked for the text with a new list" do
        expect { settings_text.with_gems([json]) }.to raise_error(Gempilot::RBSCollection::Invalid, message)
      end
    end

    context "with a byte order mark before a first line that holds a key, under a Psych that reads it whole",
            if: PsychBehavior.reads_marked_text_whole? do
      let(:text) { "#{bom}gems:\n  - name: erb\npath: .gem_rbs_collection\n" }

      it "reads the whole file, as rbs does" do
        expect(settings_text.gems).to eq([erb])
      end

      it "keeps the settings after the first line in the text with a new list" do
        expect(YAML.safe_load(settings_text.with_gems([json]).to_s)).to include("path" => ".gem_rbs_collection")
      end
    end

    context "with a byte order mark before a comment" do
      let(:text) { "#{bom}# Keep this comment\ngems:\n  - name: erb\npath: .gem_rbs_collection\n" }

      it "reads the file, as rbs does" do
        expect(settings_text.gems).to eq([erb])
      end
    end

    context "with a byte order mark and YAML that would not parse without it either" do
      let(:text) { "#{bom}gems: [\npath: .gem_rbs_collection\n" }

      it "raises the syntax error" do
        expect { settings_text.gems }.to raise_error(Psych::SyntaxError)
      end
    end
  end

  describe "#with_gems" do
    subject(:rewritten) { settings_text.with_gems([json]).to_s }

    let(:text) { "# note\npath: .gem_rbs_collection # where\ngems:\n  - name: erb\n" }

    it "gives the new list beside the other settings" do
      expect(YAML.safe_load(rewritten)).to eq("path" => ".gem_rbs_collection", "gems" => [json])
    end

    it "drops the comments" do
      expect(rewritten).not_to include("#")
    end

    it "leaves its own text as it was" do
      expect { settings_text.with_gems([json]) }.not_to(change { settings_text.to_s })
    end

    context "with a symbol setting" do
      let(:text) { "path: :here\ngems: []\n" }

      it "keeps the symbol" do
        expect(YAML.safe_load(rewritten, permitted_classes: [Symbol])).to include("path" => :here)
      end
    end

    context "with a gems list that is not a list" do
      let(:text) { "gems: json\n" }

      it "raises" do
        expect { settings_text.with_gems([json]) }.to raise_error(Gempilot::RBSCollection::Invalid)
      end
    end
  end

  describe "#to_s" do
    it "is the text" do
      expect(settings_text.to_s).to eq(text)
    end
  end
end
