require "spec_helper"

RSpec.describe Gempilot::RBSStdlib do
  subject(:rbs_stdlib) { described_class.new }

  describe "#retired?" do
    it "is true for a library rbs retired into a bundled gem" do
      expect(rbs_stdlib.retired?("logger")).to be(true)
    end

    it "is true for bigdecimal-math" do
      expect(rbs_stdlib.retired?("bigdecimal-math")).to be(true)
    end

    it "is true for set, which moved into Ruby core" do
      expect(rbs_stdlib.retired?("set")).to be(true)
    end

    it "is false for current stdlib" do
      expect(rbs_stdlib.retired?("json")).to be(false)
    end
  end

  describe "#include?" do
    it "is true for stdlib that is not a default gem" do
      expect(rbs_stdlib).to include("socket", "pathname")
    end

    it "is true for hyphenated libraries named the way rbs names them" do
      expect(rbs_stdlib).to include("io-console", "net-http")
    end

    it "is true for a library rbs ships that is not a gem" do
      expect(rbs_stdlib).to include("cgi-escape", "random-formatter")
    end

    it "is false for a library rbs retired into a bundled gem" do
      expect(rbs_stdlib).not_to include("logger", "net-smtp", "bigdecimal", "csv")
    end

    it "is false for bigdecimal-math, which rbs deprecates" do
      expect(rbs_stdlib).not_to include("bigdecimal-math")
    end

    it "is true for a default gem rbs ships signatures for" do
      expect(rbs_stdlib).to include("json")
    end

    it "is false for a default gem rbs ships no signatures for" do
      expect(rbs_stdlib).not_to include("english", "ruby2_keywords")
    end

    it "is false for a gem that does not ship with Ruby" do
      expect(rbs_stdlib).not_to include("rake")
    end

    it "is false for a path segment that is not a library" do
      expect(rbs_stdlib).not_to include("io", "net")
    end
  end
end
