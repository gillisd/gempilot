require "spec_helper"

RSpec.describe Gempilot::RBSCollection::GemsEdit do
  subject(:edit) { described_class.new(text, setting, from:, to:) }

  let(:setting) do
    Gempilot::RBSCollection::Outline.new(text, filename: "rbs_collection.yaml") { load_yaml(it) }.find_setting("gems")
  end
  let(:from) { load_yaml(text)["gems"] || [] }

  def load_yaml(yaml) = YAML.safe_load(yaml, permitted_classes: [Symbol])

  def entries(*names) = names.map { { "name" => it } }

  context "with the file rbs collection init writes, which has no gems list" do
    let(:text) do
      <<~YAML
        # Download sources
        sources:
          - type: git
            name: ruby/gem_rbs_collection
            remote: https://github.com/ruby/gem_rbs_collection.git
            revision: main
            repo_dir: gems

        # You can specify local directories as sources also.
        # - type: local
        #   path: path/to/your/local/repository

        # A directory to install the downloaded RBSs
        path: .gem_rbs_collection

        # gems:
        #   # If you want to avoid installing rbs files for gems, you can specify them here.
        #   - name: GEM_NAME
        #     ignore: true
      YAML
    end

    context "when the new list has entries" do
      let(:to) { entries("json", "erb") }

      it "adds the list after the text, keeping every line of it" do
        expect(edit.to_s).to eq("#{text}gems:\n  - name: json\n  - name: erb\n")
      end
    end

    context "when the new list is empty" do
      let(:to) { [] }

      it "adds an empty list after the text" do
        expect(edit.to_s).to eq("#{text}gems: []\n")
      end
    end
  end

  context "with a block list and comments" do
    let(:text) do
      <<~YAML
        path: .gem_rbs_collection
        gems: # the list
          # Skip loading rbs's own signatures.
          - name: rbs
            ignore: true # not used as a library
          # templates
          - name: erb
          - name: cgi
          # the end of the list
        sources: []
      YAML
    end

    context "when the new list adds an entry" do
      let(:to) { from + entries("json") }

      it "adds it after the last entry, before the comment that follows" do
        expect(edit.to_s).to eq(text.sub("  - name: cgi\n", "  - name: cgi\n  - name: json\n"))
      end
    end

    context "when the new list drops a plain entry" do
      let(:to) { from - entries("erb") }

      it "deletes its line, keeping the comment above it" do
        expect(edit.to_s).to eq(text.sub("  - name: erb\n", ""))
      end
    end

    context "when the new list drops an entry with more settings" do
      let(:to) { from.drop(1) }

      it "deletes every line of the entry" do
        expect(edit.to_s).to eq(text.sub("  - name: rbs\n    ignore: true # not used as a library\n", ""))
      end
    end

    context "when the new list puts an entry in place of the last" do
      let(:to) { from.take(2) + entries("json") }

      it "writes the new entry where the last one was" do
        expect(edit.to_s).to eq(text.sub("  - name: cgi\n", "  - name: json\n"))
      end
    end

    context "when the new list is empty" do
      let(:to) { [] }

      it "writes an empty list, keeping the comments" do
        expect(edit.to_s).to eq(<<~YAML)
          path: .gem_rbs_collection
          gems: [] # the list
            # Skip loading rbs's own signatures.
            # templates
            # the end of the list
          sources: []
        YAML
      end
    end
  end

  context "with an entry listed twice" do
    let(:text) { "gems:\n  - name: json\n  - name: erb\n  - name: json\n" }
    let(:to) { entries("json", "erb") }

    it "deletes the later listing" do
      expect(edit.to_s).to eq("gems:\n  - name: json\n  - name: erb\n")
    end
  end

  context "with a list YAML.dump wrote, its dashes at the key's column" do
    let(:text) { "gems:\n- name: erb\npath: .gem_rbs_collection\n" }
    let(:to) { entries("erb", "json") }

    it "adds the entry at the same column" do
      expect(edit.to_s).to eq("gems:\n- name: erb\n- name: json\npath: .gem_rbs_collection\n")
    end
  end

  context "with entries over several lines" do
    let(:text) do
      <<~YAML
        gems:
          - name: tsort
            source:
              type: stdlib
          - {name: erb,
             ignore: true
            }
          - name: |-
              json
          - name: cgi
      YAML
    end
    let(:to) { entries("cgi") }

    it "deletes every line of each entry it drops" do
      expect(edit.to_s).to eq("gems:\n  - name: cgi\n")
    end
  end

  context "with a list in flow style" do
    let(:text) { "gems: [{name: erb}] # the list\npath: .gem_rbs_collection\n" }

    context "when the new list has entries" do
      let(:to) { entries("erb", "json") }

      it "writes the list in block style under the key, keeping the comment" do
        expect(edit.to_s).to eq("gems: # the list\n  - name: erb\n  - name: json\npath: .gem_rbs_collection\n")
      end
    end

    context "when the new list is empty" do
      let(:to) { [] }

      it "writes an empty list" do
        expect(edit.to_s).to eq("gems: [] # the list\npath: .gem_rbs_collection\n")
      end
    end
  end

  context "with a null list" do
    let(:text) { "gems: # the list\npath: .gem_rbs_collection\n" }

    context "when the new list has entries" do
      let(:to) { entries("json") }

      it "writes the list under the key, keeping the comment" do
        expect(edit.to_s).to eq("gems: # the list\n  - name: json\npath: .gem_rbs_collection\n")
      end
    end

    context "when the new list is empty" do
      let(:to) { [] }

      it "writes an empty list" do
        expect(edit.to_s).to eq("gems: [] # the list\npath: .gem_rbs_collection\n")
      end
    end
  end

  context "without a newline at the end" do
    let(:text) { "gems:\n  - name: erb" }
    let(:to) { entries("erb", "json") }

    it "ends the last line before adding the entry" do
      expect(edit.to_s).to eq("gems:\n  - name: erb\n  - name: json\n")
    end
  end

  context "with Windows line endings" do
    let(:text) { "# the list\r\ngems:\r\n  - name: erb\r\n" }
    let(:to) { entries("erb", "json") }

    it "ends the lines it adds the same way" do
      expect(edit.to_s).to eq("# the list\r\ngems:\r\n  - name: erb\r\n  - name: json\r\n")
    end
  end

  context "with characters outside ASCII before the list's end" do
    let(:text) { "# Ünïcödé\ngems: [{name: é}] # c\n" }
    let(:to) { entries("é", "json") }

    it "counts them as characters" do
      expect(edit.to_s).to eq("# Ünïcödé\ngems: # c\n  - name: é\n  - name: json\n")
    end
  end
end
