require "spec_helper"

RSpec.describe Gempilot::GemConstant do
  def constant(input, gem_module: "MyGem", require_path: "my_gem")
    described_class.new(input: input, gem_module: gem_module, require_path: require_path)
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
      c = constant("Widget", gem_module: "My::Gem", require_path: "my/gem")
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
    it "builds the underscored source path" do
      expect(constant("Services::Auth").lib_path).to eq("lib/my_gem/services/auth.rb")
    end

    it "uses the require path for the part of the gem module an extension's sibling shares" do
      c = constant("RSpec::Widget", gem_module: "RSpec::Foo", require_path: "rspec/foo")
      expect(c.lib_path).to eq("lib/rspec/widget.rb")
    end

    it "keeps the whole require path when the gem module has fewer segments than it" do
      c = constant("Baz", gem_module: "FooBar", require_path: "foo/bar")
      expect(c.lib_path).to eq("lib/foo/bar/baz.rb")
    end

    it "uses the require path for the gem module, however it is inflected" do
      c = constant("OAuth2::Token", gem_module: "OAuth2", require_path: "oauth2")
      expect(c.lib_path).to eq("lib/oauth2/token.rb")
    end
  end

  describe "#test_path" do
    it "builds the rspec path" do
      expect(constant("Services::Auth").test_path(:rspec)).to eq("spec/my_gem/services/auth_spec.rb")
    end

    it "builds the minitest path" do
      expect(constant("Services::Auth").test_path(:minitest)).to eq("test/my_gem/services/auth_test.rb")
    end

    it "does not duplicate segments for multi-segment (hyphenated) modules" do
      c = constant("Widget", gem_module: "My::Gem", require_path: "my/gem")
      expect(c.test_path(:minitest)).to eq("test/my/gem/widget_test.rb")
    end

    context "when the constant escapes the gem module namespace" do
      it "names the minitest file after the constant" do
        c = constant("Reversal::Server", gem_module: "Reversal::Store", require_path: "reversal/store")
        expect(c.test_path(:minitest)).to eq("test/reversal/server_test.rb")
      end

      it "names the rspec file after the constant" do
        c = constant("Reversal::Server", gem_module: "Reversal::Store", require_path: "reversal/store")
        expect(c.test_path(:rspec)).to eq("spec/reversal/server_spec.rb")
      end

      it "keeps the test path in step with the source path" do
        c = constant("Reversal::Server", gem_module: "Reversal::Store", require_path: "reversal/store")
        expect(c.test_path(:minitest)).to eq(c.lib_path.sub("lib/", "test/").sub(".rb", "_test.rb"))
      end
    end
  end

  describe "#inflections" do
    it "is empty when Zeitwerk's default inflector already produces every name" do
      expect(constant("Services::TokenValidator").inflections).to eq({})
    end

    it "maps each file name Zeitwerk would read differently to its constant" do
      expect(constant("API::HTMLParser").inflections).to eq("api" => "API", "html_parser" => "HTMLParser")
    end

    it "compares against the constant the gem's loader expects, when given one" do
      expect(constant("API::HTMLParser").inflections("MyGem::API::HtmlParser")).to eq("html_parser" => "HTMLParser")
    end

    it "is empty when the expected constant has a different number of segments" do
      expect(constant("API::HTMLParser").inflections("MyGem::HtmlParser")).to eq({})
    end

    it "leaves out the part of the gem module an extension's sibling shares" do
      c = constant("MY::Widget", gem_module: "MY::GEM", require_path: "my/gem")
      expect(c.inflections).to eq({})
    end

    it "leaves out the gem module, which the gem's loader already handles" do
      c = constant("HTMLUtils::Parser", gem_module: "HTMLUtils", require_path: "html_utils")
      expect(c.inflections).to eq({})
    end
  end
end
