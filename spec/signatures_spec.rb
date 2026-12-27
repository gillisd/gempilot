require "spec_helper"

RSpec.describe "gempilot's signatures" do
  def validate(**options)
    Gempilot::Shell.capture(
      "bundle", "exec", "rbs", "--no-collection", "-r", "gempilot", "validate",
      **options
    )
  end

  it "load with only rbs core and the stdlib sig/manifest.yaml declares" do
    expect(validate(chdir: InstalledGempilot::ROOT)).to be_success
  end

  context "with rbs 3, which keeps Pathname outside core" do
    let(:dir) { InstalledGempilot::ROOT / "tmp/rbs3" }
    let(:bundle) do
      { "BUNDLE_GEMFILE" => (dir / "Gemfile").to_s, "BUNDLE_PATH" => (dir / "bundle").to_s }.merge(SpecEnv::VARS)
    end

    before do
      dir.mkpath
      (dir / "Gemfile").write(<<~GEMFILE)
        source "https://rubygems.org"
        gem "rbs", "3.9.5"
        gem "tsort" # rbs 3.9 requires it, and Ruby 4.1 drops it from the default gems
        gem "gempilot", path: "#{InstalledGempilot::ROOT}"
      GEMFILE
      next if Gempilot::Shell.capture("bundle", "check", env: bundle, unbundled: true).success?

      Gempilot::Shell.run("bundle", "install", "--quiet", env: bundle, unbundled: true)
    end

    it "load with only rbs core and the stdlib sig/manifest.yaml declares" do
      expect(validate(env: bundle, chdir: dir, unbundled: true)).to be_success
    end
  end
end
