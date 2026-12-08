require "spec_helper"

RSpec.describe Gempilot::GemConstant do
  subject(:gem_constant) { described_class.new(input:, gem_module:, require_path:, basename:) }

  let(:gem_module) { "MyGem" }
  let(:require_path) { "my_gem" }
  let(:basename) { nil }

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

  describe "#own_parts" do
    context "with a bare constant" do
      let(:input) { "Services::Auth" }

      it "is the whole input" do
        expect(gem_constant.own_parts).to eq(%w[Services Auth])
      end
    end

    context "with input that starts with the gem module" do
      let(:input) { "MyGem::Services::Auth" }

      it "leaves the gem module out" do
        expect(gem_constant.own_parts).to eq(%w[Services Auth])
      end
    end

    context "with a sibling of an extension gem" do
      let(:input) { "My::Widget" }
      let(:gem_module) { "My::Gem" }
      let(:require_path) { "my/gem" }

      it "leaves out only the segments shared with the gem module" do
        expect(gem_constant.own_parts).to eq(%w[Widget])
      end
    end

    context "with the gem module itself" do
      let(:input) { "My::Gem" }
      let(:gem_module) { "My::Gem" }
      let(:require_path) { "my/gem" }

      it "is empty" do
        expect(gem_constant.own_parts).to be_empty
      end
    end
  end

  describe "#valid?" do
    context "with a constant path" do
      let(:input) { "Services::HTMLParser" }

      it { is_expected.to be_valid }
    end

    context "with a name that is not a constant" do
      let(:input) { "foo_bar" }

      it { is_expected.not_to be_valid }
    end

    context "with a dangling namespace" do
      let(:input) { "MyGem::" }

      it { is_expected.not_to be_valid }
    end

    context "with a leading namespace separator" do
      let(:input) { "::Foo" }

      it { is_expected.not_to be_valid }
    end

    context "with a constant no file can be named after" do
      let(:input) { "Ω" }

      it { is_expected.not_to be_valid }
    end
  end

  describe "#file_name" do
    let(:input) { "CLI::Commands::AB" }

    it "is the underscored constant name" do
      expect(gem_constant.file_name).to eq("ab")
    end

    context "when given a basename" do
      let(:basename) { "a_b" }

      it "is that basename" do
        expect(gem_constant.file_name).to eq("a_b")
      end

      it "names the source file" do
        expect(gem_constant.lib_path).to eq("lib/my_gem/cli/commands/a_b.rb")
      end

      it "names the test file" do
        expect(gem_constant.test_path(:rspec)).to eq("spec/my_gem/cli/commands/a_b_spec.rb")
      end
    end
  end
end
