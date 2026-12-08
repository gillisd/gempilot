require "spec_helper"

# Runs the installed gempilot new class inside freshly created gems and runs
# what it generates. Needs network access.
RSpec.describe "gempilot new class", :integration do
  include E2EHelpers

  context "with a minitest gem" do
    before do
      create("test_gem")
      run("gempilot", "new", "class", "TestGem::Services::Auth", chdir: "test_gem")
    end

    it "generates a test that runs on its own" do
      expect(run("bundle", "exec", "ruby", "test/test_gem/services/auth_test.rb", chdir: "test_gem")).to be_success
    end

    it "generates a test the gem's test task runs" do
      expect(run("bundle", "exec", "rake", "test", chdir: "test_gem")).to be_success
    end
  end

  context "with a hyphenated minitest gem" do
    before do
      create("gempilot-encryption")
      run("gempilot", "new", "class", "Gempilot::Encryption::Services::Auth", chdir: "gempilot-encryption")
    end

    it "generates a test that runs on its own" do
      expect(run("bundle", "exec", "ruby", "test/gempilot/encryption/services/auth_test.rb",
                 chdir: "gempilot-encryption")).to be_success
    end
  end

  context "with an rspec gem" do
    before do
      create("rspec_gem", "--test", "rspec")
      run("gempilot", "new", "class", "RspecGem::Services::Auth", chdir: "rspec_gem")
    end

    it "generates a spec that loads" do
      expect(run("bundle", "exec", "rspec", "spec/rspec_gem/services/auth_spec.rb", chdir: "rspec_gem")).to be_success
    end
  end
end
