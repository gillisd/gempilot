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

    context "with a byte order mark before a first line that holds a key" do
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
    it "edits the list in place, keeping the comment and the other settings" do
      expect(settings_text.with_gems([erb, json]).to_s).to eq("#{text}  - name: json\n")
    end

    it "leaves its own text as it was" do
      expect { settings_text.with_gems([json]) }.not_to(change { settings_text.to_s })
    end

    context "when the edited text would repeat a setting a merge key gives" do
      let(:text) { "<<: {gems: [{name: erb}]}\npath: .gem_rbs_collection\n" }

      it "writes the settings out whole instead" do
        expect(settings_text.with_gems([json]).to_s).to eq(YAML.dump("gems" => [json], "path" => ".gem_rbs_collection"))
      end
    end

    context "when the text is an empty map with a tag" do
      let(:text) { "!!map {}\n" }

      it "writes the settings out whole" do
        expect(settings_text.with_gems([json]).to_s).to eq(YAML.dump("gems" => [json]))
      end
    end

    context "when the edited text would not parse" do
      let(:text) { "{path: .gem_rbs_collection}\n" }

      it "writes the settings out whole instead" do
        expect(settings_text.with_gems([json]).to_s).to eq(YAML.dump("path" => ".gem_rbs_collection", "gems" => [json]))
      end
    end

    context "when the edited text would change another setting" do
      let(:text) { "# Keep this comment\npath: .gem_rbs_collection\nnote: |\n  text" }

      it "writes the settings out whole instead" do
        expect(settings_text.with_gems([json]).to_s).to eq(
          YAML.dump("path" => ".gem_rbs_collection", "note" => "text", "gems" => [json]),
        )
      end
    end

    context "when the edit would change the blank lines a |+ block scalar keeps" do
      let(:text) { "gems:\n  - name: erb\n    note: |+\n      text\n\n  - name: cgi\n\npath: .gem_rbs_collection\n" }
      let(:noted) { { "name" => "erb", "note" => "text\n\n" } }

      it "writes the settings out whole instead" do
        expect(settings_text.with_gems([noted]).to_s).to eq(
          YAML.dump("gems" => [noted], "path" => ".gem_rbs_collection"),
        )
      end
    end

    context "when an explicit gems key has its list on the value's line" do
      let(:text) { "? gems\n: - name: erb\npath: .gem_rbs_collection\n" }

      it "writes the settings out whole" do
        expect(settings_text.with_gems([erb, json]).to_s).to eq(
          YAML.dump("gems" => [erb, json], "path" => ".gem_rbs_collection"),
        )
      end
    end

    context "when an explicit gems key ends the text without a value" do
      let(:text) { "path: .gem_rbs_collection\n? gems\n" }

      it "writes the settings out whole" do
        expect(settings_text.with_gems([json]).to_s).to eq(YAML.dump("path" => ".gem_rbs_collection", "gems" => [json]))
      end
    end

    context "with a gems list that is not a list" do
      let(:text) { "gems: json\n" }

      it "raises" do
        expect { settings_text.with_gems([json]) }.to raise_error(Gempilot::RBSCollection::Invalid)
      end
    end
  end

  describe "#rewritten_with_gems" do
    it "writes the settings with the new list whole with YAML.dump, without the comments" do
      expect(settings_text.rewritten_with_gems([erb, json]).to_s)
        .to eq(YAML.dump("path" => ".gem_rbs_collection", "gems" => [erb, json]))
    end
  end

  describe "#to_s" do
    it "is the text" do
      expect(settings_text.to_s).to eq(text)
    end
  end
end
