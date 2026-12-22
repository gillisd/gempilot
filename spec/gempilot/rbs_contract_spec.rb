require "spec_helper"

RSpec.describe "what rbs:stdlib reads from rbs" do
  before { require "rbs" }

  it "finds the retirement list as names" do
    expect(RBS::Collection::Config::LockfileGenerator::ALUMNI_STDLIBS.keys).to include("logger").and all(be_a(String))
  end

  it "finds a stdlib library by name" do
    expect(RBS::Collection::Sources::Stdlib.instance).to be_has("socket", nil)
  end

  it "finds no library it does not ship" do
    expect(RBS::Collection::Sources::Stdlib.instance).not_to be_has("rake", nil)
  end
end
