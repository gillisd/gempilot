require "spec_helper"

RSpec.describe Gempilot::StdlibSync, :tmpdir do
  include FileHelpers

  subject(:sync) { described_class.new(collection, requires:, stdlib:, prune:) }

  let(:collection) { Gempilot::RBSCollection.new(file) }
  let(:stdlib) { FixedStdlib.new(libraries: %w[json erb socket io-console tsort], retired:) }
  let(:retired) { ["logger"] }
  let(:requires) { Gempilot::GemRequires.new(root) }
  let(:prune) { false }

  def root = Pathname.pwd

  def file = root / "rbs_collection.yaml"

  def write_lib(source)
    (root / "lib").mkpath
    (root / "lib/my_gem.rb").write(source)
  end

  def listed_names
    YAML.load_file(file)["gems"].map { it["name"] }
  end

  def call_while_file_is_a_directory
    collection.names
    file.delete
    file.mkdir
    begin
      sync.call
    rescue Errno::EISDIR
      file.rmdir
    end
  end

  before { write_lib(%(require "json"\n)) }

  describe "#call" do
    context "when the collection lacks stdlib the gem requires" do
      before { file.write("gems: []\n") }

      it "says what it added" do
        expect(sync.call.map(&:to_s)).to eq(["Added json to rbs_collection.yaml"])
      end

      it "writes the library to the file" do
        sync.call
        expect(listed_names).to eq(["json"])
      end
    end

    context "when a plain entry names stdlib nothing requires" do
      before { file.write("gems:\n  - name: json\n  - name: erb\n") }

      it "reports no change" do
        expect(sync.call).to eq([])
      end

      it "still lists the entry after two calls" do
        2.times { sync.call }
        expect(listed_names).to eq(%w[json erb])
      end
    end

    context "when pruning a plain entry that names stdlib nothing requires" do
      let(:prune) { true }

      before { file.write("gems:\n  - name: json\n  - name: erb\n") }

      it "says what it removed and why" do
        expect(sync.call.map(&:to_s)).to eq(
          ["Removed erb from rbs_collection.yaml: no Ruby file in lib/ or exe/ requires it"],
        )
      end

      it "removes the entry from the file" do
        sync.call
        expect(listed_names).to eq(["json"])
      end
    end

    context "when the gem excludes files from its requires" do
      let(:requires) { Gempilot::GemRequires.new(root, exclude: ["lib/my_gem/templates/**/*.rb"]) }
      let(:prune) { true }

      before { file.write("gems:\n  - name: json\n  - name: erb\n") }

      it "says an excluded file may still require what it removed" do
        expect(sync.call.map(&:to_s)).to eq(
          ["Removed erb from rbs_collection.yaml: no Ruby file in lib/ or exe/ outside stdlib_exclude requires it"],
        )
      end
    end

    context "when a plain entry names a library rbs retired" do
      before do
        file.write("gems:\n  - name: json\n  - name: logger\n")
        write_lib(%(require "json"\nrequire "logger"\n))
      end

      it "says it removed the library because rbs retired it" do
        expect(sync.call.map(&:to_s)).to eq(
          ["Removed logger from rbs_collection.yaml: rbs no longer ships it as stdlib"],
        )
      end
    end

    context "when entries carry their own settings" do
      before do
        file.write(<<~YAML)
          gems:
            - name: json
            - name: logger
              ignore: true
            - name: erb
              ignore: true
        YAML
      end

      it "leaves the file as it is" do
        expect { sync.call }.not_to(change { read(file) })
      end
    end

    context "when an entry names a gem that is not stdlib" do
      before { file.write("gems:\n  - name: json\n  - name: steep\n") }

      it "changes nothing" do
        expect(sync.call).to be_empty
      end
    end

    context "when a required library's entry carries its own settings" do
      before { file.write("gems:\n  - name: json\n    ignore: false\n") }

      it "changes nothing" do
        expect(sync.call).to be_empty
      end
    end

    context "when rbs retires a library the gem requires" do
      let(:retired) { %w[logger json] }

      before do
        file.write("gems:\n  - name: json\n  - name: socket\n")
        write_lib(%(require "json"\nrequire "socket"\n))
      end

      it "removes the library with rbs's reason" do
        expect(sync.call.map(&:to_s)).to eq(["Removed json from rbs_collection.yaml: rbs no longer ships it as stdlib"])
      end

      it "changes nothing on the next call" do
        sync.call
        expect(sync.call).to eq([])
      end
    end

    context "when a plain entry appears twice" do
      let(:prune) { true }

      before { file.write("gems:\n  - name: json\n  - name: erb\n  - name: erb\n") }

      it "removes both" do
        sync.call
        expect(listed_names).to eq(["json"])
      end

      it "says it removed the library once" do
        expect(sync.call.map(&:to_s)).to eq(
          ["Removed erb from rbs_collection.yaml: no Ruby file in lib/ or exe/ requires it"],
        )
      end
    end

    context "when a required library's plain entry appears twice" do
      before { file.write("gems:\n  - name: json\n  - name: steep\n  - name: json\n") }

      it "lists it once" do
        sync.call
        expect(listed_names).to eq(%w[json steep])
      end

      it "says it removed the repeat" do
        expect(sync.call.map(&:to_s)).to eq(["Removed 1 repeated json entry from rbs_collection.yaml"])
      end
    end

    context "when a required library's plain entry repeats beside entries with their own settings" do
      before do
        file.write(<<~YAML)
          gems:
            - name: json
            - name: json
              ignore: true
            - name: json
            - name: json
              ignore: true
        YAML
      end

      it "removes only the repeated plain entry" do
        sync.call
        expect(YAML.load_file(file)["gems"]).to eq(
          [{ "name" => "json" }, { "name" => "json", "ignore" => true }, { "name" => "json", "ignore" => true }],
        )
      end

      it "says it removed the repeat" do
        expect(sync.call.map(&:to_s)).to eq(["Removed 1 repeated json entry from rbs_collection.yaml"])
      end
    end

    context "when a plain entry for a gem that is not stdlib appears twice" do
      before { file.write("gems:\n  - name: json\n  - name: steep\n  - name: steep\n") }

      it "leaves the file as it is" do
        expect { sync.call }.not_to(change { read(file) })
      end
    end

    context "when an entry's name is null or not a string" do
      before { file.write("gems:\n  - name: json\n  - name:\n  - name: 123\n") }

      it "leaves the file as it is" do
        expect { sync.call }.not_to(change { read(file) })
      end
    end

    context "when the collection already lists what the gem requires" do
      before { file.write("# Keep this comment\ngems:\n  - name: json\n") }

      it "leaves the file as it is" do
        expect { sync.call }.not_to(change { read(file) })
      end
    end

    context "when it both adds and removes" do
      let(:prune) { true }

      def report
        [
          "Added io-console to rbs_collection.yaml",
          "Added json to rbs_collection.yaml",
          "Added socket to rbs_collection.yaml",
          "Removed erb from rbs_collection.yaml: no Ruby file in lib/ or exe/ requires it",
        ]
      end

      before do
        file.write("gems:\n  - name: erb\n  - name: steep\n")
        write_lib(%(require "socket"\nrequire "json"\nrequire "io/console"\n))
      end

      it "reports the additions, in order, before the removals" do
        expect(sync.call.map(&:to_s)).to eq(report)
      end

      it "keeps the remaining entries' order and lists the additions after them" do
        sync.call
        expect(listed_names).to eq(%w[steep io-console json socket])
      end
    end

    context "when a save fails" do
      before do
        file.write("gems: []\n")
        call_while_file_is_a_directory
      end

      it "writes the changes on the next call" do
        sync.call
        expect(listed_names).to eq(["json"])
      end
    end

    context "when the gem's code changes between calls" do
      before do
        file.write("gems: []\n")
        sync.call
        write_lib(%(require "json"\nrequire "socket"\n))
      end

      it "reads the requires again" do
        expect(sync.call.map(&:to_s)).to eq(["Added socket to rbs_collection.yaml"])
      end
    end
  end
end
