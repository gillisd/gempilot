require "spec_helper"

# Runs the installed gempilot bump inside a gem made by gempilot create.
# Needs network access.
RSpec.describe "gempilot bump", :integration do
  include E2EHelpers
  include FileHelpers

  def version
    read("test_gem/lib/test_gem/version.rb")[/VERSION = "([^"]+)"/, 1]
  end

  before { create("test_gem") }

  it "bumps the patch version by default" do
    run("gempilot", "bump", chdir: "test_gem")
    expect(version).to eq("0.0.2")
  end

  it "bumps the given segment" do
    run("gempilot", "bump", "minor", chdir: "test_gem")
    expect(version).to eq("0.1.0")
  end

  it "fails for an unknown segment" do
    expect(run("gempilot", "bump", "hotfix", chdir: "test_gem")).not_to be_success
  end

  it "moves the gem's own entry in Gemfile.lock to the new version" do
    run("gempilot", "bump", chdir: "test_gem")
    expect(read("test_gem/Gemfile.lock")).to include("    test_gem (0.0.2)\n")
  end

  it "leaves Gemfile.lock as bundler writes it" do
    run("gempilot", "bump", chdir: "test_gem")
    expect { run("bundle", "exec", "rake", "--tasks", chdir: "test_gem") }
      .not_to(change { read("test_gem/Gemfile.lock") })
  end

  it "leaves a clean working tree after rake version:release" do
    run("bundle", "exec", "rake", "version:release", chdir: "test_gem")
    run("bundle", "exec", "rake", "--tasks", chdir: "test_gem")
    expect(run("git", "status", "--porcelain", chdir: "test_gem").output).to be_empty
  end
end
