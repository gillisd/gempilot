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

    it "is true for kconv, which rbs deprecates" do
      expect(rbs_stdlib.retired?("kconv")).to be(true)
    end

    it "is true for set, which moved into Ruby core" do
      expect(rbs_stdlib.retired?("set")).to be(true)
    end

    it "is false for current stdlib" do
      expect(rbs_stdlib.retired?("socket")).to be(false)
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

    it "is false for a default gem rbs ships no signatures for" do
      expect(rbs_stdlib).not_to include("error_highlight", "ruby2_keywords")
    end

    it "is false for a gem that does not ship with Ruby" do
      expect(rbs_stdlib).not_to include("rake")
    end

    it "is false for a path segment that is not a library" do
      expect(rbs_stdlib).not_to include("io", "net")
    end
  end

  describe "#resolve" do
    it "names io/console as io-console" do
      expect(rbs_stdlib.resolve("io/console")).to eq("io-console")
    end

    it "names net/http as net-http" do
      expect(rbs_stdlib.resolve("net/http")).to eq("net-http")
    end

    it "names a nested path with no default gem by its first segment" do
      expect(rbs_stdlib.resolve("digest/sha2")).to eq("digest")
    end

    it "names yaml, a default gem, as yaml" do
      expect(rbs_stdlib.resolve("yaml")).to eq("yaml")
    end

    it "names random/formatter as random-formatter" do
      expect(rbs_stdlib.resolve("random/formatter")).to eq("random-formatter")
    end

    it "names cgi/escape as cgi-escape" do
      expect(rbs_stdlib.resolve("cgi/escape")).to eq("cgi-escape")
    end

    it "names stdlib that is not a default gem" do
      expect(rbs_stdlib.resolve("socket")).to eq("socket")
    end

    it "names net/https as net-http, which only RubyGems knows" do
      expect(rbs_stdlib.resolve("net/https")).to eq("net-http")
    end

    it "names optionparser as optparse, which only RubyGems knows" do
      expect(rbs_stdlib.resolve("optionparser")).to eq("optparse")
    end

    it "is nil for net/smtp, a bundled gem that left stdlib" do
      expect(rbs_stdlib.resolve("net/smtp")).to be_nil
    end

    it "is nil for logger, a bundled gem that left stdlib" do
      expect(rbs_stdlib.resolve("logger")).to be_nil
    end

    it "is nil for bigdecimal/math, whose rbs library is deprecated" do
      expect(rbs_stdlib.resolve("bigdecimal/math")).to be_nil
    end

    it "is nil for a default gem rbs ships no signatures for" do
      expect([rbs_stdlib.resolve("error_highlight"), rbs_stdlib.resolve("ruby2_keywords")]).to eq([nil, nil])
    end

    it "is nil for a gem that does not ship with Ruby" do
      expect(rbs_stdlib.resolve("rake")).to be_nil
    end

    it "is nil for a path of the gem's own" do
      expect(rbs_stdlib.resolve("my_gem/version")).to be_nil
    end
  end

  context "with an rbs that lacks what it reads" do
    def missing(name) = "rbs #{RBS::VERSION} has no #{name}, which rbs:stdlib reads to tell what is stdlib"

    before { require "rbs" }

    it "names the missing retirement list" do
      hide_const("RBS::Collection::Config::LockfileGenerator::ALUMNI_STDLIBS")
      expect { rbs_stdlib.retired?("logger") }
        .to raise_error(described_class::Unsupported, missing("RBS::Collection::Config::LockfileGenerator::ALUMNI_STDLIBS"))
    end

    it "names the missing stdlib source" do
      hide_const("RBS::Collection::Sources::Stdlib")
      expect { rbs_stdlib.include?("socket") }
        .to raise_error(described_class::Unsupported, missing("RBS::Collection::Sources::Stdlib#has?"))
    end

    it "names the missing stdlib source when a path is resolved" do
      hide_const("RBS::Collection::Sources::Stdlib")
      expect { rbs_stdlib.resolve("socket") }.to raise_error(described_class::Unsupported)
    end
  end
end
