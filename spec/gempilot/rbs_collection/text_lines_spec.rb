require "spec_helper"

RSpec.describe Gempilot::RBSCollection::TextLines do
  subject(:lines) { described_class.new(text) }

  let(:text) { "# note\r\ngems: []\n" }

  def char(code) = code.chr(Encoding::UTF_8)

  describe "#to_a" do
    it "lists the lines without their line breaks" do
      expect(lines.to_a).to eq(["# note", "gems: []"])
    end

    context "with every line break libyaml counts" do
      let(:text) { "a\nb\r\nc\rd#{char(0x85)}e#{char(0x2028)}f#{char(0x2029)}g" }

      it "splits at each, keeping the last line, which has none" do
        expect(lines.to_a).to eq(%w[a b c d e f g])
      end
    end
  end

  describe "#each" do
    it "returns the lines" do
      expect(lines.each { nil }).to be(lines)
    end

    it "gives an enumerator without a block" do
      expect(lines.each).to be_an(Enumerator)
    end
  end

  describe "#[]" do
    it "is a line without its line break" do
      expect(lines[0]).to eq("# note")
    end

    it "is empty past the last line" do
      expect(lines[5]).to eq("")
    end
  end

  describe "#size" do
    it "counts the lines" do
      expect(lines.size).to eq(2)
    end
  end

  describe "#offset" do
    it "is where a mark's line and column fall in the text" do
      expect(lines.offset(1, 6)).to eq(text.index("[]"))
    end

    it "puts the line after the last at the text's end" do
      expect(lines.offset(2, 0)).to eq(text.length)
    end

    it "puts a mark past that at the text's end too" do
      expect(lines.offset(3, 2)).to eq(text.length)
    end
  end

  describe "#newline" do
    it "is the text's first line break" do
      expect(lines.newline).to eq("\r\n")
    end

    context "with lone CRs" do
      let(:text) { "# note\rgems: []\r" }

      it "is CR" do
        expect(lines.newline).to eq("\r")
      end
    end

    context "with no line break" do
      let(:text) { "gems: []" }

      it "is LF" do
        expect(lines.newline).to eq("\n")
      end
    end
  end

  describe "#ends_with_break?" do
    it "is true when the last line ends with a line break" do
      expect(lines.ends_with_break?).to be(true)
    end

    context "with a last line that has none" do
      let(:text) { "gems: []" }

      it "is false" do
        expect(lines.ends_with_break?).to be(false)
      end
    end

    context "with a last line that ends with LS" do
      let(:text) { "gems: []#{char(0x2028)}" }

      it "is true" do
        expect(lines.ends_with_break?).to be(true)
      end
    end
  end
end
