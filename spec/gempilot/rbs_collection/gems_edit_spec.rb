require "spec_helper"

RSpec.describe Gempilot::RBSCollection::GemsEdit do
  subject(:edit) { described_class.new(text, outline, from:, to:) }

  let(:outline) { Gempilot::RBSCollection::Outline.new(text, filename: "rbs_collection.yaml") { load_yaml(it) } }
  let(:from) { load_yaml(text)["gems"] || [] }

  def load_yaml(yaml) = YAML.safe_load(yaml, permitted_classes: [Symbol])

  def entries(*names) = names.map { { "name" => it } }

  def char(code) = code.chr(Encoding::UTF_8)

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

  context "with the other line breaks libyaml counts: NEL, LS, PS and a lone CR" do
    let(:text) { "# NEL#{char(0x85)}# LS#{char(0x2028)}# PS#{char(0x2029)}gems:\r  - name: erb\r" }
    let(:to) { entries("erb", "json") }

    it "counts lines as libyaml does, ending the lines it adds with CR" do
      expect(edit.to_s).to eq("#{text}  - name: json\r")
    end
  end

  context "with a block scalar at the end and no newline after it" do
    let(:text) { "gems:\n  - name: erb\nnote: |\n  text" }
    let(:to) { entries("erb", "json") }

    it "leaves the end of the text as it was" do
      expect(edit.to_s).to eq("gems:\n  - name: erb\n  - name: json\nnote: |\n  text")
    end
  end

  context "with a document end marker and no gems list" do
    let(:text) { "path: .gem_rbs_collection\n...\n# after the document\n" }
    let(:to) { entries("json") }

    it "adds the list before the marker" do
      expect(edit.to_s).to eq("path: .gem_rbs_collection\ngems:\n  - name: json\n...\n# after the document\n")
    end
  end

  context "with comments indented under entries" do
    let(:rbs_entry) { "  - name: rbs\n    ignore: true\n  \n    # rbs ships its own signatures\n" }
    let(:text) { "gems:\n#{rbs_entry}  - name: erb\n    # templates\n\npath: .gem_rbs_collection\n" }

    context "when the new list drops one" do
      let(:to) { entries("erb") }

      it "deletes its comment with it, and the blank line between" do
        expect(edit.to_s).to eq(text.sub(rbs_entry, ""))
      end
    end

    context "when the new list adds an entry after one" do
      let(:to) { from + entries("json") }

      it "adds the entry after its comment" do
        expect(edit.to_s).to eq(text.sub("    # templates\n", "    # templates\n  - name: json\n"))
      end
    end
  end

  context "with entries whose dash stands on a line of its own" do
    let(:text) { "gems:\n  -\n    name: erb\n  - # cgi\n    name: cgi\n" }

    context "when the new list drops one" do
      let(:to) { entries("cgi") }

      it "deletes its dash's line too" do
        expect(edit.to_s).to eq("gems:\n  - # cgi\n    name: cgi\n")
      end
    end

    context "when the new list adds an entry" do
      let(:to) { from + entries("json") }

      it "adds it at the dashes' column" do
        expect(edit.to_s).to eq("#{text}  - name: json\n")
      end
    end
  end

  context "with a list in flow style over several lines, with comments inside" do
    let(:text) do
      "gems: [ # the gems\n  {name: erb},   # templates\n  # the CLI\n  {name: json},\n] # the list\n" \
        "path: .gem_rbs_collection\n"
    end

    context "when the new list has entries" do
      let(:to) { entries("json", "cgi") }

      it "keeps the comments, above the list it writes in block style" do
        expect(edit.to_s).to eq(
          "gems: # the list\n  # the gems\n  # templates\n  # the CLI\n  - name: json\n  - name: cgi\n" \
          "path: .gem_rbs_collection\n",
        )
      end
    end

    context "when the new list is empty" do
      let(:to) { [] }

      it "keeps the comments under the empty list" do
        expect(edit.to_s).to eq(
          "gems: [] # the list\n  # the gems\n  # templates\n  # the CLI\npath: .gem_rbs_collection\n",
        )
      end
    end
  end

  context "with a comment inside a bracketed list, and Windows line endings" do
    let(:text) { "gems: [\r\n  {name: erb},   # templates\r\n] # the list\r\npath: .gem_rbs_collection\r\n" }
    let(:to) { entries("erb", "json") }

    it "keeps the comment without its line break" do
      expect(edit.to_s).to eq(
        "gems: # the list\r\n  # templates\r\n  - name: erb\r\n  - name: json\r\npath: .gem_rbs_collection\r\n",
      )
    end
  end

  context "with comments inside the entries of a bracketed list" do
    let(:text) do
      "gems: [\n  {name: erb, # templates\n   ignore: true},\n  name: cgi # the CGI\n]\npath: .gem_rbs_collection\n"
    end
    let(:to) { from.take(1) }

    it "keeps them too" do
      expect(edit.to_s).to eq(
        "gems:\n  # templates\n  # the CGI\n  - name: erb\n    ignore: true\npath: .gem_rbs_collection\n",
      )
    end
  end

  context "without a line break at the end, when the new list puts an entry in place of the last" do
    let(:text) { "gems:\n  - name: erb\n  - name: logger" }
    let(:to) { entries("erb", "json") }

    it "writes the new entry where the last one was" do
      expect(edit.to_s).to eq("gems:\n  - name: erb\n  - name: json\n")
    end
  end

  context "with an entry whose last key has no value" do
    let(:text) do
      "gems:\n  - name: cgi\n  - name: erb\n    ? ignore\n\n# Keep this comment\npath: .gem_rbs_collection\n"
    end
    let(:to) { entries("cgi") }

    it "ends the entry at that key, keeping the comment after it" do
      expect(edit.to_s).to eq("gems:\n  - name: cgi\n\n# Keep this comment\npath: .gem_rbs_collection\n")
    end
  end

  context "with an entry whose last value is a list of one empty item" do
    let(:text) { "gems:\n  - name: erb\n    list:\n      -\n  - name: cgi\n" }
    let(:to) { entries("cgi") }

    it "ends the entry at that list's dash" do
      expect(edit.to_s).to eq("gems:\n  - name: cgi\n")
    end
  end

  context "with a tag on the key's line, when the new list is empty" do
    let(:text) { "# Keep this comment\ngems: !!seq # the list\n  - name: erb\npath: .gem_rbs_collection\n" }
    let(:to) { [] }

    it "writes the empty list after the tag" do
      expect(edit.to_s).to eq("# Keep this comment\ngems: !!seq [] # the list\npath: .gem_rbs_collection\n")
    end
  end

  context "with an anchor on the key's line, when the new list is empty" do
    let(:text) { "gems: &list # the list\n  - name: erb\npath: .gem_rbs_collection\n" }
    let(:to) { [] }

    it "writes the empty list after the anchor" do
      expect(edit.to_s).to eq("gems: &list [] # the list\npath: .gem_rbs_collection\n")
    end
  end

  context "with a tag on a bracketed list" do
    let(:text) { "gems: !!seq [{name: erb}] # the list\npath: .gem_rbs_collection\n" }

    context "when the new list is empty" do
      let(:to) { [] }

      it "keeps the tag" do
        expect(edit.to_s).to eq("gems: !!seq [] # the list\npath: .gem_rbs_collection\n")
      end
    end

    context "when the new list has entries" do
      let(:to) { entries("erb", "json") }

      it "keeps the tag on the key's line" do
        expect(edit.to_s).to eq("gems: !!seq # the list\n  - name: erb\n  - name: json\npath: .gem_rbs_collection\n")
      end
    end
  end

  context "with a bracketed list on a line of its own" do
    let(:text) { "gems: # the list\n  [{name: erb}] # templates\npath: .gem_rbs_collection\n" }

    context "when the new list has entries" do
      let(:to) { entries("erb", "json") }

      it "writes the block list in its place" do
        expect(edit.to_s).to eq(
          "gems: # the list\n  # templates\n  - name: erb\n  - name: json\npath: .gem_rbs_collection\n",
        )
      end
    end

    context "when the new list is empty" do
      let(:to) { [] }

      it "writes the empty list on that line" do
        expect(edit.to_s).to eq("gems: # the list\n  []\n  # templates\npath: .gem_rbs_collection\n")
      end
    end
  end

  context "with a bracketed list on the last line, with no line break after it" do
    let(:text) { "gems:\n  [{name: erb}]" }
    let(:to) { entries("erb", "json") }

    it "writes the block list in its place, with no blank line before it" do
      expect(edit.to_s).to eq("gems:\n  - name: erb\n  - name: json\n")
    end
  end

  context "with a null list under a key indented three columns" do
    let(:text) { "   # Keep this comment\n   gems: # the list\n   path: .gem_rbs_collection\n" }
    let(:to) { entries("json") }

    it "writes the list two columns past the key" do
      expect(edit.to_s).to eq(
        "   # Keep this comment\n   gems: # the list\n     - name: json\n   path: .gem_rbs_collection\n",
      )
    end
  end

  context "with the settings indented, and no gems list" do
    let(:text) { " # Keep this comment\n path: .gem_rbs_collection\n" }
    let(:to) { entries("json") }

    it "adds the list at the settings' column" do
      expect(edit.to_s).to eq("#{text} gems:\n   - name: json\n")
    end
  end

  context "with an explicit key first, and no gems list" do
    let(:text) { "? path\n: .gem_rbs_collection\n" }
    let(:to) { entries("json") }

    it "adds the list at the settings' column" do
      expect(edit.to_s).to eq("#{text}gems:\n  - name: json\n")
    end
  end

  context "with a tag on the map, an explicit key first, and no gems list" do
    let(:text) { "# Keep this comment\n--- !!map\n? path\n: .gem_rbs_collection\n" }
    let(:to) { entries("json") }

    it "adds the list at the settings' column" do
      expect(edit.to_s).to eq("#{text}gems:\n  - name: json\n")
    end
  end

  context "with a null list tagged !!null" do
    let(:text) { "gems: !!null # the list\npath: .gem_rbs_collection\n" }

    context "when the new list has entries" do
      let(:to) { entries("json") }

      it "drops the tag, which no list can carry" do
        expect(edit.to_s).to eq("gems: # the list\n  - name: json\npath: .gem_rbs_collection\n")
      end
    end

    context "when the new list is empty" do
      let(:to) { [] }

      it "writes an empty list without the tag" do
        expect(edit.to_s).to eq("gems: [] # the list\npath: .gem_rbs_collection\n")
      end
    end
  end

  context "with a comment inside a bracketed list under a key indented three columns" do
    let(:text) { "   # Keep this comment\n   gems: [ # templates\n     {name: erb}]\n   path: .gem_rbs_collection\n" }
    let(:to) { entries("erb", "json") }
    let(:edited) do
      [
        "   # Keep this comment",
        "   gems:",
        "     # templates",
        "     - name: erb",
        "     - name: json",
        "   path: .gem_rbs_collection",
        "",
      ].join("\n")
    end

    it "puts the comment at the list's column" do
      expect(edit.to_s).to eq(edited)
    end
  end

  context "with a null written out on a line of its own" do
    let(:text) { "gems:\n  null # nothing yet\npath: .gem_rbs_collection\n" }

    context "when the new list has entries" do
      let(:to) { entries("json") }

      it "writes the block list in its place, keeping its comment" do
        expect(edit.to_s).to eq("gems:\n  # nothing yet\n  - name: json\npath: .gem_rbs_collection\n")
      end
    end

    context "when the new list is empty" do
      let(:to) { [] }

      it "writes the empty list on that line, keeping its comment" do
        expect(edit.to_s).to eq("gems:\n  []\n  # nothing yet\npath: .gem_rbs_collection\n")
      end
    end
  end

  context "with a tagged null on a line of its own" do
    let(:text) { "gems:\n  !!null # nothing yet\npath: .gem_rbs_collection\n" }

    context "when the new list has entries" do
      let(:to) { entries("json") }

      it "writes the block list in its place, keeping the comment" do
        expect(edit.to_s).to eq("gems:\n  # nothing yet\n  - name: json\npath: .gem_rbs_collection\n")
      end
    end

    context "when the new list is empty" do
      let(:to) { [] }

      it "writes the empty list on that line, without the tag, keeping the comment" do
        expect(edit.to_s).to eq("gems:\n  []\n  # nothing yet\npath: .gem_rbs_collection\n")
      end
    end
  end

  context "with an anchored null on a line of its own" do
    let(:text) { "gems:\n  &none\npath: .gem_rbs_collection\n" }
    let(:to) { entries("json") }

    it "writes the block list in its place" do
      expect(edit.to_s).to eq("gems:\n  - name: json\npath: .gem_rbs_collection\n")
    end
  end

  context "with comments between a null's anchor and its value" do
    let(:text) { "gems: &list # stdlib the gem requires\n  # add entries below\n  ~\npath: .gem_rbs_collection\n" }
    let(:to) { entries("json") }

    it "keeps them above the list" do
      expect(edit.to_s).to eq(
        "gems:\n  # stdlib the gem requires\n  # add entries below\n  - name: json\npath: .gem_rbs_collection\n",
      )
    end
  end

  context "with a byte order mark before the only setting, and no gems list" do
    let(:text) { "#{char(0xFEFF)}path: .gem_rbs_collection\n" }
    let(:to) { entries("json") }

    it "adds the list at the column libyaml gives that setting" do
      expect(edit.to_s).to eq("#{text} gems:\n   - name: json\n")
    end
  end
end
