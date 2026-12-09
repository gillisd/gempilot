require "spec_helper"

RSpec.describe Gempilot::GemConstant do
  def constant(input, gem_module: "MyGem", require_path: "my_gem", file_names: nil)
    described_class.new(input:, gem_module:, require_path:, file_names:)
  end

  describe "#qualified" do
    it "prepends the gem module to a bare suffix" do
      expect(constant("Services::Auth").qualified).to eq("MyGem::Services::Auth")
    end

    it "leaves an already-rooted constant unchanged" do
      expect(constant("MyGem::Services::Auth").qualified).to eq("MyGem::Services::Auth")
    end

    it "matches on the root segment for multi-segment modules" do
      c = constant("My::Widget", gem_module: "My::Gem", require_path: "my/gem")
      expect(c.qualified).to eq("My::Widget")
    end

    it "prepends the full module to a bare suffix under a multi-segment module" do
      c = constant("Widget", gem_module: "My::Gem", require_path: "my/gem", file_names: %w[widget])
      expect(c.qualified).to eq("My::Gem::Widget")
    end
  end

  describe "#namespaces / #name" do
    it "splits the qualified constant", :aggregate_failures do
      c = constant("Services::Auth")
      expect(c.namespaces).to eq(%w[MyGem Services])
      expect(c.name).to eq("Auth")
    end
  end

  describe "#lib_path" do
    it "builds the source path from the loader's file names" do
      expect(constant("Services::Auth", file_names: %w[services auth]).lib_path).to eq("lib/my_gem/services/auth.rb")
    end
  end

  describe "#test_path" do
    it "builds the rspec path" do
      expect(constant("Services::Auth",
                      file_names: %w[services auth]).test_path(:rspec)).to eq("spec/my_gem/services/auth_spec.rb")
    end

    it "builds the minitest path" do
      expect(constant("Services::Auth",
                      file_names: %w[services auth]).test_path(:minitest)).to eq("test/my_gem/services/auth_test.rb")
    end

    it "does not duplicate segments for multi-segment (hyphenated) modules" do
      c = constant("Widget", gem_module: "My::Gem", require_path: "my/gem", file_names: %w[widget])
      expect(c.test_path(:minitest)).to eq("test/my/gem/widget_test.rb")
    end

    context "when the constant escapes the gem module namespace" do
      it "names the minitest file after the constant" do
        c = constant("Reversal::Server", gem_module: "Reversal::Store", require_path: "reversal/store",
                                         file_names: %w[server])
        expect(c.test_path(:minitest)).to eq("test/reversal/server_test.rb")
      end

      it "names the rspec file after the constant" do
        c = constant("Reversal::Server", gem_module: "Reversal::Store", require_path: "reversal/store",
                                         file_names: %w[server])
        expect(c.test_path(:rspec)).to eq("spec/reversal/server_spec.rb")
      end

      it "keeps the test path in step with the source path" do
        c = constant("Reversal::Server", gem_module: "Reversal::Store", require_path: "reversal/store",
                                         file_names: %w[server])
        expect(c.test_path(:minitest)).to eq(c.lib_path.sub("lib/", "test/").sub(".rb", "_test.rb"))
      end
    end
  end

  describe "directories the gem module shares" do
    it "come from the require path, however the module is spelled" do
      expect(constant("OAuth2::Token", gem_module: "OAuth2", require_path: "oauth2", file_names: %w[token]).lib_path)
        .to eq("lib/oauth2/token.rb")
    end

    it "stop at the segments a sibling of an extension shares" do
      expect(constant("RSpec::Widget", gem_module: "RSpec::Foo", require_path: "rspec/foo",
                                       file_names: %w[widget]).lib_path)
        .to eq("lib/rspec/widget.rb")
    end
  end

  describe "without file names from the gem's loader" do
    it "has no paths" do
      expect { constant("Services::Auth").lib_path }.to raise_error(ArgumentError, /no file names/)
    end
  end

  describe "#own_parts" do
    it "leaves out the gem module" do
      expect(constant("MyGem::Services::Auth").own_parts).to eq(%w[Services Auth])
    end

    it "is empty for the gem module itself" do
      expect(constant("My::Gem", gem_module: "My::Gem", require_path: "my/gem").own_parts).to be_empty
    end
  end

  describe "with file names from the gem's loader" do
    subject(:gem_constant) do
      described_class.new(input: "API::HTMLParser", gem_module: "MyGem", require_path: "my_gem",
                          file_names: %w[api parser_html])
    end

    it "names the source file with them" do
      expect(gem_constant.lib_path).to eq("lib/my_gem/api/parser_html.rb")
    end

    it "names the test file with them" do
      expect(gem_constant.test_path(:rspec)).to eq("spec/my_gem/api/parser_html_spec.rb")
    end
  end
end
