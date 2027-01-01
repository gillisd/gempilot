require "spec_helper"

RSpec.describe Gempilot::RBSCollection::Lock, :tmpdir do
  subject(:lock) { described_class.new("rbs_collection.lock.yaml") }

  def write_lock(*gems, gemfile_lock_path: "Gemfile.lock")
    settings = { "path" => ".gem_rbs_collection", "gems" => gems, "gemfile_lock_path" => gemfile_lock_path }
    File.write("rbs_collection.lock.yaml", YAML.dump(settings))
  end

  def pinned(name, version, type: "rubygems")
    { "name" => name, "version" => version, "source" => { "type" => type } }
  end

  # A Gemfile.lock with one spec line per [name, version] pair.
  def write_gemfile_lock(*specs)
    lines = specs.map { |name, version| "    #{name} (#{version})\n" }.join
    dependencies = specs.map(&:first).uniq.map { "  #{it}\n" }.join
    File.write("Gemfile.lock", "GEM\n  remote: https://rubygems.org/\n  specs:\n#{lines}\n" \
                               "PLATFORMS\n  ruby\n\nDEPENDENCIES\n#{dependencies}")
  end

  describe "#stale_pins" do
    context "when every gem pinned from RubyGems is the version the bundle has" do
      before do
        write_lock(pinned("rbs", "4.4.1"), pinned("prism", "2.3.0"))
        write_gemfile_lock(["rbs", "4.4.1"], ["prism", "2.3.0"])
      end

      it "is empty" do
        expect(lock.stale_pins).to be_empty
      end
    end

    context "when the bundle has moved on from a pinned version" do
      before do
        write_lock(pinned("rbs", "4.2.0"), pinned("prism", "2.3.0"))
        write_gemfile_lock(["rbs", "4.4.1"], ["prism", "2.3.0"])
      end

      it "names the gem, the pinned version and the bundle's" do
        expect(lock.stale_pins).to eq(["rbs 4.2.0, but the bundle has 4.4.1"])
      end
    end

    context "when an entry comes from the gem collection or stdlib" do
      before do
        write_lock(pinned("rake", "13.4", type: "git"), pinned("json", "0", type: "stdlib"))
        write_gemfile_lock(["rake", "13.4.2"], ["json", "2.21.2"])
      end

      it "leaves it out, since its version names signatures, not the gem" do
        expect(lock.stale_pins).to be_empty
      end
    end

    context "when the bundle no longer has a pinned gem" do
      before do
        write_lock(pinned("rbs", "4.2.0"))
        write_gemfile_lock(["rake", "13.4.2"])
      end

      it "leaves it out" do
        expect(lock.stale_pins).to be_empty
      end
    end

    context "when the bundle has a gem for several platforms" do
      before do
        write_lock(pinned("prism", "2.3.0"))
        write_gemfile_lock(["prism", "2.3.0"], ["prism", "2.3.0-x86_64-linux"])
      end

      it "compares the version alone" do
        expect(lock.stale_pins).to be_empty
      end
    end

    context "when the lock names its Gemfile.lock by a path of its own" do
      before do
        Dir.mkdir("config")
        write_lock(pinned("rbs", "4.2.0"), gemfile_lock_path: "../Gemfile.lock")
        File.rename("rbs_collection.lock.yaml", "config/rbs_collection.lock.yaml")
        write_gemfile_lock(["rbs", "4.4.1"])
      end

      it "reads that Gemfile.lock, relative to the lock" do
        expect(described_class.new("config/rbs_collection.lock.yaml").stale_pins)
          .to eq(["rbs 4.2.0, but the bundle has 4.4.1"])
      end
    end

    context "when there is no lock yet" do
      it "is empty" do
        expect(lock.stale_pins).to be_empty
      end
    end
  end

  describe "#verify" do
    let(:stale) do
      "rbs_collection.lock.yaml pins rbs 4.2.0, but the bundle has 4.4.1. rbs would install it without " \
        "those gems' dependencies: run rake rbs:collection:update to re-resolve the lock"
    end

    before { write_gemfile_lock(["rbs", "4.4.1"]) }

    it "returns the lock when nothing is stale" do
      write_lock(pinned("rbs", "4.4.1"))
      expect(lock.verify).to be(lock)
    end

    it "raises Stale, naming each stale pin and the task that re-resolves them" do
      write_lock(pinned("rbs", "4.2.0"))
      expect { lock.verify }.to raise_error(Gempilot::RBSCollection::Lock::Stale, stale)
    end
  end
end
