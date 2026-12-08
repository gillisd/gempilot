require "spec_helper"

RSpec.describe Gempilot::RBSStdlib do
  subject(:rbs_stdlib) { described_class.new }

  describe "#names" do
    it "includes stdlib libraries that are not default gems" do
      expect(rbs_stdlib.names).to include("socket", "pathname")
    end

    it "names hyphenated libraries the way rbs does" do
      expect(rbs_stdlib.names).to include("io-console", "net-http")
    end

    it "includes default gems rbs ships signatures for" do
      expect(rbs_stdlib.names).to include("json")
    end

    it "leaves out a default gem rbs ships no signatures for" do
      expect(rbs_stdlib.names).not_to include("english", "ruby2_keywords")
    end

    it "leaves out a gem that does not ship with Ruby" do
      expect(rbs_stdlib.names).not_to include("rake")
    end

    it "is sorted" do
      expect(rbs_stdlib.names).to eq(rbs_stdlib.names.sort)
    end
  end
end
