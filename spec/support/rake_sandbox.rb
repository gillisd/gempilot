## Runs each example with its own Rake application, inside an empty temporary directory.
##
##   RSpec.describe Gempilot::ZeitwerkTask do
##     include RakeSandbox
##
##     it "defines zeitwerk:validate" do
##       described_class.new(root: Dir.pwd)
##       expect(Rake::Task).to be_task_defined("zeitwerk:validate")
##     end
##   end
module RakeSandbox
  def self.included(group)
    group.around do |example|
      old_app = Rake.application
      begin
        Rake.application = Rake::Application.new
        Dir.mktmpdir("rake_sandbox") { |dir| Dir.chdir(dir) { example.run } }
      ensure
        Rake.application = old_app
      end
    end
  end
end
