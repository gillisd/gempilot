require "spec_helper"

RSpec.describe Gempilot::RBSCollection::SettingsFile, :tmpdir do
  include FileHelpers

  subject(:settings_file) { described_class.new(file) }

  let(:file) { Pathname("rbs_collection.yaml") }

  def latin1(text) = text.encode(Encoding::ISO_8859_1).b

  def euro = 0x20AC.chr(Encoding::UTF_8)

  def bom = 0xFEFF.chr(Encoding::UTF_8)

  def utf8(path) = File.read(path, encoding: Encoding::UTF_8)

  shared_context "with Ruby reading files as" do |external, internal = nil|
    around do |example|
      saved_external = Encoding.default_external
      saved_internal = Encoding.default_internal
      begin
        Encoding.default_external = external
        Encoding.default_internal = internal
        example.run
      ensure
        Encoding.default_external = saved_external
        Encoding.default_internal = saved_internal
      end
    end
  end

  describe "#gems" do
    it "lists the entries" do
      file.write("gems:\n  - name: erb\n")
      expect(settings_file.gems).to eq([{ "name" => "erb" }])
    end

    it "gives entries its caller can't change" do
      file.write("gems:\n  - name: erb\n")
      expect(settings_file.gems.first).to be_frozen
    end

    it "is empty when the gems list is null" do
      file.write("gems:\n")
      expect(settings_file.gems).to be_empty
    end

    it "is empty when the file has no gems list" do
      file.write("path: .gem_rbs_collection\n")
      expect(settings_file.gems).to be_empty
    end

    it "reads a symbol, as rbs does" do
      file.write("gems:\n  - name: erb\n    source: :stdlib\n")
      expect(settings_file.gems).to eq([{ "name" => "erb", "source" => :stdlib }])
    end

    it "reads a file with a key that is not a string, as rbs does" do
      file.write("? [a, b]\n: 1\ngems: []\n")
      expect(settings_file.gems).to be_empty
    end

    it "raises naming the file for YAML that does not parse" do
      file.write("gems: [\n")
      expect { settings_file.gems }.to raise_error(Psych::SyntaxError, a_string_including("(#{file})"))
    end

    it "raises for an empty file, saying how to get a fresh one" do
      file.write("")
      expect { settings_file.gems }.to raise_error(
        Gempilot::RBSCollection::Invalid,
        "#{file}: the file is empty: restore it, or delete it so rbs collection init writes a fresh one, got nil",
      )
    end

    it "raises for a file that holds null" do
      file.write("--- null\n")
      expect { settings_file.gems }.to raise_error(
        Gempilot::RBSCollection::Invalid, a_string_ending_with("writes a fresh one, got nil")
      )
    end

    it "raises for a file that holds false" do
      file.write("--- false\n")
      expect { settings_file.gems }.to raise_error(
        Gempilot::RBSCollection::Invalid, a_string_ending_with("writes a fresh one, got false")
      )
    end

    it "raises for a file that is a list" do
      file.write("- name: json\n")
      expect { settings_file.gems }.to raise_error(
        Gempilot::RBSCollection::Invalid, %(#{file}: the file must be a map of settings, got [{"name" => "json"}])
      )
    end

    it "raises for a file with a second YAML document" do
      file.write("gems: []\n---\nfoo: 1\n")
      expect { settings_file.gems }.to raise_error(
        Gempilot::RBSCollection::Invalid, "#{file}: the file must hold one YAML document, got 2"
      )
    end

    it "raises for a second YAML document even when the first is empty" do
      file.write("---\n---\ngems:\n- name: json\n")
      expect { settings_file.gems }.to raise_error(
        Gempilot::RBSCollection::Invalid, "#{file}: the file must hold one YAML document, got 2"
      )
    end

    it "raises for a setting given twice" do
      file.write("gems:\n- name: steep\ngems:\n- name: erb\n")
      expect { settings_file.gems }.to raise_error(
        Gempilot::RBSCollection::Invalid, %(#{file}: each setting must appear once, got ["gems"])
      )
    end

    it "raises for a list key given twice" do
      file.write("? [a, b]\n: 1\n? [a, b]\n: 2\ngems: []\n")
      expect { settings_file.gems }.to raise_error(
        Gempilot::RBSCollection::Invalid, %(#{file}: each setting must appear once, got [["a", "b"]])
      )
    end

    it "raises for a setting given twice inside a gems entry" do
      file.write("gems:\n  - name: erb\n    ignore: true\n    ignore: false\n")
      expect { settings_file.gems }.to raise_error(
        Gempilot::RBSCollection::Invalid, %(#{file}: each setting must appear once, got ["ignore"])
      )
    end

    it "reads a quoted key and a plain key that load differently as two settings, as rbs does" do
      file.write(%("1": a\n1: b\ngems: []\n))
      expect(settings_file.gems).to be_empty
    end

    it "raises naming the file for YAML aliases, which rbs does not load" do
      file.write("base: &base []\ngems: *base\n")
      expect { settings_file.gems }.to raise_error(
        Gempilot::RBSCollection::Invalid,
        a_string_starting_with("#{file}: the file holds YAML that rbs does not load, got"),
      )
    end

    it "raises naming the file for a value of a class rbs does not load" do
      file.write("since: 2024-01-01\ngems: []\n")
      expect { settings_file.gems }.to raise_error(
        Gempilot::RBSCollection::Invalid,
        %(#{file}: the file holds YAML that rbs does not load, got "Tried to load unspecified class: Date"),
      )
    end

    it "raises naming the file for a tagged value rbs can't convert" do
      file.write("ratio: !!float abc\ngems: []\n")
      expect { settings_file.gems }.to raise_error(
        Gempilot::RBSCollection::Invalid,
        %(#{file}: the file holds YAML that rbs does not load, got "invalid value for Float(): \\"abc\\""),
      )
    end

    it "reads a map with two merge keys, as rbs does" do
      file.write("gems: []\n<<: {path: .gem_rbs_collection}\n<<: {sources: []}\n")
      expect(settings_file.gems).to be_empty
    end

    it "raises for a merged map that repeats a setting, which the merge would override" do
      file.write("gems:\n- name: steep\n<<: {gems: [{name: erb}]}\n")
      expect { settings_file.gems }.to raise_error(
        Gempilot::RBSCollection::Invalid, %(#{file}: each setting must appear once, got ["gems"])
      )
    end

    context "with an ordered map" do
      let(:message) do
        "#{file}: the file must not use ordered maps (!!omap), which Psych loads keeping one key and value " \
          "per entry: write a plain map instead, got [\"tag:yaml.org,2002:omap\"]"
      end

      it "raises, saying to write a plain map instead" do
        file.write("gems: []\nx: !!omap [{a: 1}]\n")
        expect { settings_file.gems }.to raise_error(Gempilot::RBSCollection::Invalid, message)
      end
    end

    it "raises for an ordered map under the local tag, nested in a gems entry" do
      file.write("gems:\n  - name: json\n    x: [{y: !omap [{a: 1}, {a: 2}]}]\n")
      expect { settings_file.gems }.to raise_error(
        Gempilot::RBSCollection::Invalid, a_string_ending_with(%(write a plain map instead, got ["!omap"]))
      )
    end

    it "raises naming the file for a value tagged as a type it can't hold" do
      file.write("gems: []\nx: !!str {a: 1}\n")
      expect { settings_file.gems }.to raise_error(
        Gempilot::RBSCollection::Invalid,
        a_string_starting_with("#{file}: the file holds YAML that rbs does not load, got"),
      )
    end

    it "raises naming the file for YAML nested deeper than the loader's stack" do
      file.write("gems: []\nx: #{"[" * 2_000}#{"]" * 2_000}\n")
      expect { settings_file.gems }.to raise_error(
        Gempilot::RBSCollection::Invalid,
        %(#{file}: the file holds YAML that rbs does not load, got "stack level too deep"),
      )
    end

    it "raises for a gems list that is not a list" do
      file.write("gems: json\n")
      expect { settings_file.gems }.to raise_error(
        Gempilot::RBSCollection::Invalid, %(#{file}: "gems" must be a list of entries like "- name: json", got "json")
      )
    end

    it "raises for a gems entry that is not a map" do
      file.write("gems:\n  - json\n")
      expect { settings_file.gems }.to raise_error(
        Gempilot::RBSCollection::Invalid, %(#{file}: each "gems" entry must be a map like "name: json", got "json")
      )
    end

    it "raises for a byte order mark before a first line that holds a key, which makes rbs read only that key" do
      file.write("#{bom}gems: []\npath: .gem_rbs_collection\n")
      expect { settings_file.gems }.to raise_error(
        Gempilot::RBSCollection::Invalid, a_string_ending_with("remove the mark, got #{bom.inspect}")
      )
    end
  end

  describe "#write" do
    let(:json) { { "name" => "json" } }

    before { file.write("# Keep this comment\npath: .gem_rbs_collection\ngems: []\n") }

    it "replaces the gems list and keeps the other settings" do
      settings_file.write(gems: [json])
      expect(YAML.load_file(file)).to eq("path" => ".gem_rbs_collection", "gems" => [json])
    end

    it "keeps the file's comments" do
      settings_file.write(gems: [json])
      expect(read(file)).to eq("# Keep this comment\npath: .gem_rbs_collection\ngems:\n  - name: json\n")
    end

    it "leaves later reads the gems list it wrote" do
      settings_file.write(gems: [json])
      expect(settings_file.gems).to eq([json])
    end

    it "keeps none of the objects it was given" do
      list = [{ "name" => "json" }]
      settings_file.write(gems: list)
      list << "junk"
      expect(settings_file.gems).to eq([json])
    end

    it "returns the file" do
      expect(settings_file.write(gems: [])).to be(settings_file)
    end

    it "writes the file in place, keeping its inode" do
      expect { settings_file.write(gems: [json]) }.not_to(change { file.stat.ino })
    end

    it "keeps a byte order mark before a comment, which rbs reads past" do
      file.write("#{bom}# Keep this comment\ngems: []\n")
      settings_file.write(gems: [json])
      expect(utf8(file)).to eq("#{bom}# Keep this comment\ngems:\n  - name: json\n")
    end

    context "when the file is read-only" do
      before do
        skip "root can write a read-only file" if Process.euid.zero?
        file.chmod(0o444)
      end

      it "raises, leaving later reads the gems list the file holds", :aggregate_failures do
        expect { settings_file.write(gems: [json]) }.to raise_error(Errno::EACCES)
        expect(settings_file.gems).to be_empty
      end
    end

    context "when the file has a hard link" do
      before { File.link(file, "linked.yaml") }

      it "writes the content the link shares" do
        settings_file.write(gems: [json])
        expect(YAML.load_file("linked.yaml")["gems"]).to eq([json])
      end
    end

    context "when the file is a symlink" do
      before do
        Pathname("real.yaml").write(read(file))
        file.delete
        file.make_symlink("real.yaml")
      end

      it "keeps the symlink" do
        settings_file.write(gems: [json])
        expect(file).to be_symlink
      end

      it "writes the file the symlink points to" do
        settings_file.write(gems: [json])
        expect(YAML.load_file("real.yaml")["gems"]).to eq([json])
      end
    end

    context "when Ruby reads files as US-ASCII, as under the C locale" do
      include_context "with Ruby reading files as", Encoding::US_ASCII

      before { file.write("# Paquets réservés\ngems: []\n") }

      it "keeps a comment outside ASCII" do
        settings_file.write(gems: [json])
        expect(utf8(file)).to eq("# Paquets réservés\ngems:\n  - name: json\n")
      end

      it "raises naming the file for bytes that are neither UTF-8 nor ASCII, as rbs does" do
        file.binwrite(latin1("# Paquets réservés\ngems: []\n"))
        expect { settings_file.gems }.to raise_error(Psych::SyntaxError, a_string_including("(#{file})"))
      end

      it "writes an entry outside ASCII in UTF-8, in a file all in ASCII" do
        file.write("path: .gem_rbs_collection\ngems: []\n")
        settings_file.write(gems: [{ "name" => "é" }])
        expect(utf8(file)).to eq("path: .gem_rbs_collection\ngems:\n  - name: é\n")
      end
    end

    context "when Ruby reads files as ISO-8859-1, as under a Latin-1 locale, and the file is in it" do
      include_context "with Ruby reading files as", Encoding::ISO_8859_1

      before { file.binwrite(latin1("# Paquets réservés\npath: répertoire\ngems: []\n")) }

      it "writes it back in that encoding, so rbs reads the same settings and comment" do
        settings_file.write(gems: [json])
        expect(file.binread).to eq(latin1("# Paquets réservés\npath: répertoire\ngems:\n  - name: json\n"))
      end

      it "writes the settings whole with YAML.dump, as the full rewrite did, for an entry no bytes would give rbs" do
        settings_file.write(gems: [{ "name" => "名" }])
        expect(file.binread).to eq(YAML.dump("path" => "répertoire", "gems" => [{ "name" => "名" }]).b)
      end
    end

    context "when Ruby reads files as ISO-8859-1, and a UTF-8 file converts to text rbs refuses" do
      include_context "with Ruby reading files as", Encoding::ISO_8859_1

      before { file.binwrite("# Édité par rake rbs:stdlib\ngems: []\n".b) }

      it "raises naming the file, as rbs does" do
        expect { settings_file.gems }.to raise_error(Psych::SyntaxError, a_string_including("(#{file})"))
      end
    end

    context "when Ruby reads files as ISO-8859-7, and a UTF-8 file has bytes that keep it from converting" do
      include_context "with Ruby reading files as", Encoding::ISO_8859_7

      before do
        file.binwrite("# Ρυθμίσεις του rbs\npath: .gem_rbs_collection\ngems:\n  - name: set # πλέον στον πυρήνα\n".b)
      end

      it "leaves rbs able to read it once the edit drops those bytes" do
        settings_file.write(gems: [json])
        expect(YAML.safe_load(file.read)).to eq("path" => ".gem_rbs_collection", "gems" => [json])
      end

      it "writes the settings whole in ISO-8859-7 when a kept comment has a character it lacks" do
        file.binwrite("# café\npath: Ρυθμίσεις\ngems:\n  - name: set # ή\n".b)
        settings_file.write(gems: [])
        expect(YAML.safe_load(file.read)).to eq("path" => "Ρυθμίσεις", "gems" => [])
      end
    end

    context "when Ruby reads files as Windows-1252, and the file's bytes are UTF-8 only by chance" do
      include_context "with Ruby reading files as", Encoding::Windows_1252

      before { file.binwrite("# prix: Â#{euro}\ngems: []\n".encode(Encoding::Windows_1252).b) }

      it "reads and writes it in Windows-1252" do
        settings_file.write(gems: [json])
        expect(file.binread).to eq("# prix: Â#{euro}\ngems:\n  - name: json\n".encode(Encoding::Windows_1252).b)
      end
    end

    context "when Ruby converts what it reads to UTF-8 under the C locale" do
      include_context "with Ruby reading files as", Encoding::US_ASCII, Encoding::UTF_8

      before { file.binwrite("# Paquets réservés\ngems: []\n".b) }

      it "reads the file's bytes as they are" do
        settings_file.write(gems: [json])
        expect(file.binread).to eq("# Paquets réservés\ngems:\n  - name: json\n".b)
      end
    end

    context "when a setting is a symbol" do
      before { file.write("path: :collection\ngems: []\n") }

      it "keeps the symbol" do
        settings_file.write(gems: [json])
        expect(YAML.load_file(file, permitted_classes: [Symbol])["path"]).to eq(:collection)
      end
    end
  end

  describe "#name" do
    it "is the file's name without its directory" do
      expect(settings_file.name).to eq("rbs_collection.yaml")
    end
  end
end
