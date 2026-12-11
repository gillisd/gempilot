require "spec_helper"

RSpec.describe Gempilot::RBSCollection::FileText do
  subject(:file_text) { described_class.new(bytes, locale:) }

  let(:locale) { Encoding::UTF_8 }

  def latin1(text) = text.encode(Encoding::ISO_8859_1).b

  def euro = 0x20AC.chr(Encoding::UTF_8)

  context "with UTF-8 bytes" do
    let(:bytes) { "# café\ngems: []\n".b }

    it "reads them as UTF-8" do
      expect(file_text.text).to eq("# café\ngems: []\n")
    end

    it "gives a new text as its UTF-8 bytes" do
      expect(file_text.encode("# café\ngems:\n  - name: json\n")).to eq("# café\ngems:\n  - name: json\n".b)
    end
  end

  context "with bytes in the locale's encoding" do
    let(:locale) { Encoding::ISO_8859_1 }
    let(:bytes) { latin1("# café\npath: répertoire\ngems: []\n") }

    it "reads them in that encoding" do
      expect(file_text.text).to eq("# café\npath: répertoire\ngems: []\n")
    end

    it "gives a new text back in that encoding" do
      expect(file_text.encode("# café\npath: répertoire\ngems:\n  - name: json\n"))
        .to eq(latin1("# café\npath: répertoire\ngems:\n  - name: json\n"))
    end

    it "gives a new text with a character that encoding lacks in UTF-8" do
      expect(file_text.encode("# café\npath: répertoire\ngems:\n  - name: 名\n"))
        .to eq("# café\npath: répertoire\ngems:\n  - name: 名\n".b)
    end
  end

  context "with UTF-8 bytes under a locale in another encoding" do
    let(:locale) { Encoding::ISO_8859_1 }
    let(:bytes) { "# Gergő\ngems: []\n".b }

    it "reads them as UTF-8" do
      expect(file_text.text).to eq("# Gergő\ngems: []\n")
    end
  end

  context "with bytes that are UTF-8 only by chance, holding a control character YAML refuses" do
    let(:locale) { Encoding::Windows_1252 }
    let(:bytes) { "# prix: Â#{euro}\ngems: []\n".encode(Encoding::Windows_1252).b }

    it "reads them in the locale's encoding" do
      expect(file_text.text).to eq("# prix: Â#{euro}\ngems: []\n")
    end
  end

  context "with a character its encoding writes two ways, before and after what changes" do
    let(:locale) { Encoding::Windows_31J }
    let(:near) { [0x87, 0x90].pack("C*") }
    let(:bytes) { "# ".b + near + "\ngems: []\n# ".b + near + "\n".b }

    it "keeps that character's bytes" do
      expect(file_text.encode(file_text.text.sub("gems: []", "gems:\n  - name: json")))
        .to eq("# ".b + near + "\ngems:\n  - name: json\n# ".b + near + "\n".b)
    end
  end

  context "with bytes in an encoding Ruby splits into characters otherwise than it converts them" do
    let(:locale) { Encoding::Big5_HKSCS }
    let(:bytes) { "# 我哋嘅設定\npath: .gem_rbs_collection\ngems: []\n".encode(Encoding::Big5_HKSCS).b }
    let(:new_text) { "# 我哋嘅設定\npath: .gem_rbs_collection\ngems:\n  - name: json\n" }

    it "gives the new text in that encoding throughout" do
      expect(file_text.encode(new_text)).to eq(new_text.encode(Encoding::Big5_HKSCS).b)
    end

    context "when the kept bytes would not even be Big5-HKSCS" do
      let(:bytes) { "gems: []\n# 啲咗啲咗定定\npath: .gem_rbs_collection\n".encode(Encoding::Big5_HKSCS).b }
      let(:new_text) { "gems:\n  - name: json\n# 啲咗啲咗定定\npath: .gem_rbs_collection\n" }

      it "gives the new text in that encoding throughout" do
        expect(file_text.encode(new_text)).to eq(new_text.encode(Encoding::Big5_HKSCS).b)
      end
    end
  end

  context "with bytes in the locale's encoding that are UTF-8 by chance once an edit drops the rest" do
    let(:locale) { Encoding::ISO_8859_7 }
    let(:greek) { [0x396, 0xAC].map { it.chr(Encoding::UTF_8) }.join }
    let(:bytes) { "gems:\n  - name: set # #{0xAD.chr(Encoding::UTF_8)}\n# #{greek}\n".encode(Encoding::ISO_8859_7).b }

    it "still writes the new text in that encoding" do
      expect(file_text.encode("gems: []\n# #{greek}\n")).to eq("gems: []\n# #{greek}\n".encode(Encoding::ISO_8859_7).b)
    end
  end

  context "with UTF-8 bytes holding a character YAML refuses, U+FFFE" do
    let(:locale) { Encoding::Windows_1252 }
    let(:marker) { [0xEF, 0xBF, 0xBE] }
    let(:bytes) { "# #{marker.pack("C*")} marker\ngems: []\n".b }

    it "reads them in the locale's encoding, where each byte is a character" do
      expect(file_text.text).to eq("# #{marker.map { it.chr(Encoding::UTF_8) }.join} marker\ngems: []\n")
    end
  end

  context "with UTF-8 bytes holding NEL, a line break YAML allows, under a locale in another encoding" do
    let(:locale) { Encoding::ISO_8859_1 }
    let(:bytes) { "# café#{0x85.chr(Encoding::UTF_8)}gems: []\n".b }

    it "reads them as UTF-8" do
      expect(file_text.text).to eq("# café#{0x85.chr(Encoding::UTF_8)}gems: []\n")
    end
  end

  context "with bytes that are not UTF-8 and do not convert from the locale's encoding" do
    let(:locale) { Encoding::US_ASCII }
    let(:bytes) { latin1("# café\ngems: []\n") }

    it "takes them as UTF-8, for YAML to refuse" do
      expect(file_text.text).to eq(latin1("# café\ngems: []\n").force_encoding(Encoding::UTF_8))
    end
  end
end
