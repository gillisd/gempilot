require "spec_helper"

RSpec.describe "gempilot's signatures" do
  subject(:validation) do
    Gempilot::Shell.capture(
      "bundle", "exec", "rbs", "--no-collection", "-r", "gempilot", "-r", "prism", "validate",
      chdir: InstalledGempilot::ROOT
    )
  end

  it "load in a gem that bundles gempilot, with only core and prism" do
    expect(validation).to be_success
  end
end
