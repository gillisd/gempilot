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

  context "with rbs 3, which keeps Pathname outside core", :tmpdir do
    let(:bundle) do
      { "BUNDLE_GEMFILE" => File.expand_path("Gemfile"), "BUNDLE_PATH" => (InstalledGempilot::ROOT / "tmp/rbs3").to_s }
    end

    before do
      Pathname("Gemfile").write(<<~GEMFILE)
        source "https://rubygems.org"
        gem "rbs", "~> 3.9.0"
        gem "gempilot", path: "#{InstalledGempilot::ROOT}"
      GEMFILE
      Gempilot::Shell.run("bundle", "install", "--quiet", "--prefer-local", env: bundle, unbundled: true)
    end

    it "load with only rbs core and the stdlib sig/manifest.yaml declares" do
      expect(validate(env: bundle, unbundled: true)).to be_success
    end
  end
end
