# rbs Collection Review Fixes (4c86f5b) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

> **Status:** executed in 057fedb..1d9d3f9, then revised by later review rounds. Where this plan and the code differ, the code, `CLAUDE.md` and the spec doc are current. In particular:
> - `RBSStdlib#resolve` replaced `#library_for`.
> - gempilot's signatures need no prism signatures, so the check is `rbs --no-collection -r gempilot validate`, run under the bundle's rbs and under rbs 3.9.
> - `sig/manifest.yaml` declares `pathname`.
> - Writes stay in place.
> - A write edits only the `gems:` list in the file's text (`RBSCollection::GemsEdit`), so comments stay; `RBSCollection::SettingsText` holds the reading checks and falls back to `YAML.dump` when the edit would not read back as the new settings. `SettingsFile#write` takes `gems:`.
> - An empty file's message says to restore it, or delete it.

**Goal:** Fix the findings of the PR #32 review at commit 4c86f5b:
- gempilot's signatures must load in any gem that bundles it;
- the collection objects must keep their state to themselves and compare the way their roles require;
- every doc must say only what the code does.

**Architecture:**
- `RBSCollection::Entry` becomes a frozen value (`Data`).
- `RBSCollection::Document` becomes `RBSCollection::SettingsFile`. It owns every check on the file, including the `gems:` list, and keeps its settings current after a write.
- `RBSCollection` delegates with plain methods instead of Forwardable, never hands out its list, and saves only a list that differs from the file's.
- `Addition` and `Removal` become plain command objects.
- `StdlibRequires#to_s` says where it looked, so `StdlibSync` no longer asks.
- Task 9 (optional) moves require-path naming into `RBSStdlib` and turns `StdlibRequires` into `GemRequires`. `GemRequires` lists require paths, so `StdlibSync` holds the only stdlib.

**Tech Stack:** Ruby 4.0, rbs 4.2.0, Psych, Prism, RSpec.

**Spec:** `docs/superpowers/specs/2026-12-08-rbs-stdlib-sync-spec.md`. Task 8 corrects it and Task 9 amends it.

## Global Constraints

- `spec/gempilot/rbs_task_spec.rb` is the behaviour contract:
  - its existing examples pass unchanged;
  - output lines and `Invalid` messages keep their exact text.
- gempilot's `sig/` must load with only core and prism. `bundle exec rbs --no-collection -r gempilot -r prism validate` exits 0, which means no `sig/` file names Forwardable or any other stdlib library.
- New tests are RSpec only. They use `subject`, Pathname, `FileHelpers#read`, and the `:tmpdir` tag (`RSpec.describe X, :tmpdir do` with relative paths) instead of `Dir.mktmpdir` plus `FileUtils.rm_r`. Convert each spec file a task touches.
- A test that passes on its first run pins existing behaviour. Prove that it can fail: apply the mutation its step names, watch the test fail, then revert.
- Never shell out directly; use `Gempilot::Shell`. Put every `rescue` inside an explicit `begin ... end`.
- RDoc is one or two plain sentences, then a real example with its output. Run each example you write or change in a scratch directory and compare the output.
- Commits end with `Claude-Session: https://claude.ai/code/session_01NVL7F8qtqLFKtHbj3c5Ske`.
- **The gate** after every task: `bundle exec rspec --exclude-pattern "spec/e2e/**/*_spec.rb"`, `bundle exec rubocop` and `bundle exec rake rbs:validate`, all green. Run them one at a time, because concurrent `rbs collection install` runs clash on the git lock in `~/.cache/rbs`.

## Review Focus

1. **A plain entry listed twice** (`- name: erb` twice, and nothing requires erb): both entries go and nothing raises. Value equality makes the first removal delete both, so the second finds nothing. Tested in Task 6.
2. **An entry whose name is missing or not a string** (`- name:` or `- name: 123`): left alone, as rbs leaves it, and never passed to `RBSStdlib`. Tested in Task 1.
3. **A save that fails, then another sync**: the second sync writes the changes. Tested in Task 4.
4. **`stdlib_exclude:` given one glob as a String**: works like a one-element list. Tested in Task 7.
5. **Deleting an entry the list doesn't hold**: changes nothing, and `save` then leaves the file's bytes alone. Tested in Task 4.

---

### Task 1: Entry is a frozen value

**Files:**
- Modify: `lib/gempilot/rbs_collection/entry.rb`, `sig/gempilot/rbs_collection/entry.rbs`, and `lib/gempilot/rbs_collection.rb` (`#save`)
- Test: `spec/gempilot/rbs_collection/entry_spec.rb`, `spec/gempilot/rbs_collection_spec.rb`

**Interfaces:**
- Produces: `RBSCollection::Entry = Data.define(:settings)`.
  - Construction: `Entry.new(Hash)` or `Entry.new(settings: Hash)`, and `Entry.named(String) -> Entry`.
  - `#settings -> Hash[String, untyped]` is a deep-frozen copy of the hash it was given.
  - `#name -> untyped` is the `name` value as YAML gave it.
  - `#plain? -> bool` is true only for exactly `{ "name" => <String> }`.
  - `==`, `eql?` and `hash` compare by settings.
  - `#to_h` is now Data's, `{ settings: ... }`, so callers use `#settings`.

- [ ] **Step 1: Write the failing tests** in `entry_spec.rb`. Declare `subject(:entry) { described_class.new({ "name" => "json", "ignore" => true }) }` and `subject(:named) { described_class.named("json") }`.
  - `.named`: `expect(named.settings).to eq("name" => "json")` and `expect(named).to be_plain`.
  - `#plain?` is false for each of these, one example each:
    - `{ "name" => "erb", "ignore" => false }`
    - `{ "name" => "erb", "version" => "4.0" }`
    - `{ "name" => "erb", "source" => { "type" => "stdlib" } }`
    - `{ "name" => nil }`
    - `{ "name" => 123 }`
  - `#==`: `expect(described_class.named("erb")).to eq(described_class.new({ "name" => "erb" }))`.
  - `#settings`: with `settings = { "name" => "erb", "source" => { "type" => "stdlib" } }`, `described_class.new(settings).settings["source"]` is frozen and `settings["source"]` is not.
  - Delete the `#to_h` example. In `rbs_collection_spec.rb`, change `map(&:to_h)` to `map(&:settings)`.
- [ ] **Step 2: Run** `bundle exec rspec spec/gempilot/rbs_collection/entry_spec.rb spec/gempilot/rbs_collection_spec.rb`.
  - Expected: FAIL. `settings` is undefined, `==` is false, and the `nil` and `123` names count as plain.
  - The `ignore: false`, `version` and `source` examples already pass. Mutate `plain?` to `!settings["ignore"]`, watch those three fail, then revert.
- [ ] **Step 3: Implement.**
  - Override `initialize(settings:)` to call `super(settings: Ractor.make_shareable(settings, copy: true))`.
  - In `named`, pass braces: `new({ "name" => name })`. Without braces, Ruby passes the string keys as keywords and Data raises `missing keyword: :settings`.
  - `RBSCollection#save` writes `map(&:settings)`.
  - In the sig, declare `class Entry < Data` with `self.new` overloads and `name: () -> untyped`.
  - In the RDoc example, use braces too.
- [ ] **Step 4: Run the gate.** Expected: all green.
- [ ] **Step 5: Commit** with the message "Make RBSCollection::Entry a frozen value". Include this plan file.

### Task 2: SettingsFile owns every check on the file

**Files:**
- Rename with `git mv`:
  - `lib/gempilot/rbs_collection/document.rb` → `settings_file.rb`
  - `sig/gempilot/rbs_collection/document.rbs` → `settings_file.rbs`
  - `spec/gempilot/rbs_collection/document_spec.rb` → `settings_file_spec.rb`
- Modify: `lib/gempilot/rbs_collection.rb`, `sig/gempilot/rbs_collection.rbs`
- Test: `spec/gempilot/rbs_collection_spec.rb`

**Interfaces:**
- Produces: `RBSCollection::SettingsFile.new(path)`, whose only public methods are:
  - `#name -> String`;
  - `#gems -> Array[Hash[String, untyped]]`, the validated `gems:` list, `[]` when `gems:` is null or absent;
  - `#write(Hash) -> void`, which merges the updates, writes the file, and only then keeps the merged settings for later reads and writes.
- Removed: `refuse` becomes private, and `[]`, `require "forwardable"` and `extend Forwardable` go.
- Moved: `NOT_A_LIST` and `ENTRY_NOT_A_MAP` come here from `RBSCollection`, with the same texts.
- Changed: `RBSCollection` holds `@settings_file` and builds its entries from `settings_file.gems`. Its `listed` method and both constants are deleted.

- [ ] **Step 1: Rename.**
  - `git mv` the three files.
  - Rename the class, `@document`/`document` to `@settings_file`/`settings_file`, and the spec's subject.
  - Run `bundle exec rspec spec/gempilot/rbs_collection spec/gempilot/rbs_collection_spec.rb spec/zeitwerk_spec.rb`. Expected: PASS, since this is only a rename.
- [ ] **Step 2: Write the failing tests** in `settings_file_spec.rb`, using `:tmpdir` and `let(:file) { Pathname("rbs_collection.yaml") }`.
  - **Rewrite the `#[]` examples as `#gems` examples, keeping each file and message:**
    - empty, null, false, a list, two documents, and a repeated key;
    - `"gems:\n  - name: erb\n    source: :stdlib\n"` reads the Symbol;
    - `"? [a, b]\n: 1\ngems: []\n"` gives `[]`.
    - Delete the `#[]` and `#refuse` examples.
  - **New `#gems` examples:**
    - `"gems:\n  - name: erb\n"` gives `[{ "name" => "erb" }]`.
    - `"gems:\n"` and `"path: x\n"` each give `[]`.
    - `"gems: [\n"` raises `Psych::SyntaxError` with a message that includes `"(#{file})"`.
  - **Moved `#gems` examples:** take the "gems list is not a list" and "entry is not a map" examples out of `rbs_collection_spec.rb` and rewrite them here with the same messages.
  - **`#write` examples:**
    - It keeps a Symbol. With `"path: :collection\ngems: []\n"`, after `write("gems" => [])`, `YAML.load_file(file, permitted_classes: [Symbol])["path"]` is `:collection`.
    - A second write keeps the first. After `write("path" => "elsewhere")` and then `write("gems" => [{ "name" => "json" }])`, `YAML.load_file(file)` is `{ "path" => "elsewhere", "gems" => [{ "name" => "json" }] }`.
    - `#gems` after a `#write` is the list just written.
- [ ] **Step 3: Run** `bundle exec rspec spec/gempilot/rbs_collection/settings_file_spec.rb`.
  - Expected: FAIL. `gems` is undefined, and the second write undoes the first.
  - The SyntaxError and Symbol-write examples already pass. Apply two mutations, one at a time, and watch each example fail before reverting: pass `filename: nil` to `Outline`, and use `YAML.safe_dump` in place of `YAML.dump`.
- [ ] **Step 4: Implement** the interface above.
  - **Class RDoc**, in two sentences: "The settings of an `rbs_collection.yaml`, read the way rbs reads them. It raises Invalid, naming the file, when rbs can't use the file as settings or a rewrite would lose content from it; YAML that does not parse raises `Psych::SyntaxError`, which names the file too."
  - **Class example:** a file that lists erb, and `settings_file.gems # => [{"name" => "erb"}]`.
  - **`#write` RDoc:** say that a rewrite drops comments and reformats the file.
  - **`Invalid` RDoc:** "Raised, naming the file, for an `rbs_collection.yaml` that rbs can't use as settings or that a rewrite would lose content from." This replaces "not shaped the way rbs reads it", which was wrong because rbs reads a file with several documents.
- [ ] **Step 5: Run the gate.** Expected: all green.
- [ ] **Step 6: Commit** with the message "Move every check on rbs_collection.yaml into RBSCollection::SettingsFile".

### Task 3: gempilot's signatures load in any gem that bundles it

**Files:**
- Create: `spec/signatures_spec.rb`
- Modify: `lib/gempilot/rbs_collection.rb`, `sig/gempilot/rbs_collection.rbs`, `rbs_collection.yaml`, `rbs_collection.lock.yaml`
- Test: `spec/gempilot/rbs_collection_spec.rb`

**Interfaces:**
- Produces:
  - `RBSCollection#each`, which returns an `Enumerator` when called without a block. With a block, it yields each entry and returns `self`.
  - `#to_s`, which returns `settings_file.name`.
  - The private list is named `gems`, so `Enumerable#entries` works and returns a copy.
  - No Forwardable.

- [ ] **Step 1: Write the failing tests.**
  - **`spec/signatures_spec.rb`:** `RSpec.describe "gempilot's signatures"`, with the example "load in a gem that bundles gempilot, with only core and prism".
    - It runs `Gempilot::Shell.capture("bundle", "exec", "rbs", "--no-collection", "-r", "gempilot", "-r", "prism", "validate", chdir: InstalledGempilot::ROOT)` and expects the result to be a success.
    - `-r gempilot` loads `sig/` the way a consumer's `rbs collection` does.
  - **`rbs_collection_spec.rb`:**
    - `expect(collection.each { nil }).to be(collection)`.
    - `expect(collection.each).to be_an(Enumerator)`.
    - `collection.entries.clear` leaves `collection.names == %w[erb tsort]`.
- [ ] **Step 2: Run** `bundle exec rspec spec/signatures_spec.rb spec/gempilot/rbs_collection_spec.rb`. Expected: FAIL.
  - The signatures spec fails with `Could not find mixin: Forwardable` in `sig/gempilot/rbs_collection.rbs`.
  - `each` returns the Array.
  - `entries` raises NoMethodError because it is private.
  - The Enumerator example already passes. Drop `return enum_for(:each) unless block_given?` and watch it fail.
- [ ] **Step 3: Implement.**
  - Remove `require "forwardable"`, `extend Forwardable` and both `def_delegator` lines, and write `each` and `to_s` out in full.
  - In the sig, drop `extend Forwardable` and declare `each: () { (Entry) -> void } -> self | () -> Enumerator[Entry, self]`.
- [ ] **Step 4: Run** `bundle exec rake rbs:validate`. Expected:
  - it prints `Removed forwardable from rbs_collection.yaml: no Ruby file in lib/ or exe/ requires it`;
  - `git diff rbs_collection.lock.yaml` shows `forwardable` dropped;
  - rbs reports no errors.
- [ ] **Step 5: Check a real consumer gem.**
  - In a scratch directory, write a minimal gem:
    - `Gemfile` with `source "https://rubygems.org"`, `gem "rake"`, `gem "rbs"` and `gem "gempilot", path: "<this checkout>"`. Do not add `require: false`.
    - `Rakefile` with `require "gempilot/rbs_task"` and `Gempilot::RBSTask.new`.
    - `lib/my_gem.rb` with `require "json"`.
    - `sig/my_gem.rbs` with `module MyGem\nend`.
  - Run `bundle install --quiet && bundle exec rake rbs:validate`.
  - Expected: exit 0. At 4c86f5b this failed with `NoMixinFoundError`.
  - If `/tmp/claude-1000/-workspace-gempilot-wts-gempilot-require-relatives/24edb95b-acba-482f-b4a9-a48333fdaa16/scratchpad/review-4c86f5b/ex8_task/my_gem` still exists, use it instead.
- [ ] **Step 6: Run the gate.** Expected: all green.
- [ ] **Step 7: Commit** with the message "Delegate without Forwardable so gempilot's signatures load in any gem". Include the YAML file and the lockfile.

### Task 4: RBSCollection's commands return it, and save writes only a changed list

**Files:**
- Modify: `lib/gempilot/rbs_collection.rb`, `sig/gempilot/rbs_collection.rbs`, `lib/gempilot/stdlib_sync.rb`
- Test: `spec/gempilot/rbs_collection_spec.rb`, `spec/gempilot/stdlib_sync_spec.rb`

**Interfaces:**
- Consumes: `Entry#settings` and `Entry#==` from Task 1, and `SettingsFile#gems` and `#write` from Task 2.
- Produces:
  - `#add(String) -> self`.
  - `#delete(Entry) -> self` removes every entry equal to the one given. If none is equal, nothing changes.
  - `#save -> self` writes only when `map(&:settings) != settings_file.gems`.
  - `#inspect -> String` returns `"#<Gempilot::RBSCollection rbs_collection.yaml>"`.
  - `StdlibSync#call` calls `save` every time.

- [ ] **Step 1: Write the failing tests.**
  - **Fixture** in `rbs_collection_spec.rb`: `"# Keep this comment\npath: .gem_rbs_collection\ngems:\n  - name: erb\n  - name: tsort\n    ignore: true\n    source:\n      type: stdlib\n"`. Update the `#each` expectation to match.
  - **Return values:** `#add` and `#delete` each return the collection (`be(collection)`).
  - **`#delete` finds an equal entry that is not first:** `collection.delete(described_class::Entry.new({ "name" => "tsort", "ignore" => true, "source" => { "type" => "stdlib" } }))` leaves `names == ["erb"]`.
  - **`#save` leaves an unchanged file alone:** with no changes, `expect { collection.save }.not_to(change { read(file) })`. The same holds after deleting `Entry.named("json")`, which the list doesn't hold.
  - **`#save` keeps the kept entries' settings:** after `add("json")`, the file loads to `{ "path" => ".gem_rbs_collection", "gems" => [{ "name" => "erb" }, { "name" => "tsort", "ignore" => true, "source" => { "type" => "stdlib" } }, { "name" => "json" }] }`.
  - **`#inspect`** is `"#<Gempilot::RBSCollection rbs_collection.yaml>"`.
  - **Retry after a failed save,** in `stdlib_sync_spec.rb` (now `:tmpdir`), under the context "when a save fails, the next call writes the changes":
    1. Write `gems: []`, with lib requiring json.
    2. Call `collection.names` to load the collection.
    3. Replace `file` with a directory, so the write raises `Errno::EISDIR` even when running as root.
    4. Call `sync.call` inside `begin ... rescue Errno::EISDIR`, then `file.rmdir`.
    5. Call `sync.call` again and expect `listed_names == ["json"]`.
- [ ] **Step 2: Run** `bundle exec rspec spec/gempilot/rbs_collection_spec.rb spec/gempilot/stdlib_sync_spec.rb`. Expected: FAIL.
  - `add` returns the Array and `delete` returns the Entry.
  - `save` rewrites an unchanged file and drops its comment.
  - The second `sync.call` finds no changes, so it skips the save.
  - `inspect` dumps the object graph.
  - The "keeps the settings" and "not first" examples already pass. Make `save` write `settings.slice("name", "ignore")`, then make `delete` call `gems.shift`. Watch the matching example fail after each mutation, and revert.
- [ ] **Step 3: Implement** the interface above.
  - Drop `unless changes.empty?` from `StdlibSync#call`.
  - Sig: `add`, `delete` and `save` return `self`; add `inspect`.
  - `#save` RDoc: it writes the list back beside the file's other settings, only when the list differs from the file's, and a rewrite drops comments.
- [ ] **Step 4: Run the gate.** Expected: all green.
- [ ] **Step 5: Commit** with the message "Return the collection from its commands, and save only a list that changed".

### Task 5: Addition and Removal are plain command objects

**Files:**
- Modify: `lib/gempilot/rbs_collection/addition.rb`, `lib/gempilot/rbs_collection/removal.rb`, and their sigs
- Test: `spec/gempilot/rbs_collection/addition_spec.rb`, `spec/gempilot/rbs_collection/removal_spec.rb`

**Interfaces:**
- Produces:
  - `Addition.new(collection, name)` and `Removal.new(collection, entry, reason)`, each with `#apply -> void` and `#to_s -> String`.
  - Their readers are private, and equality is identity.
  - Both sigs still `include _Change`.

- [ ] **Step 1: Write the failing tests**, with both specs tagged `:tmpdir`.
  - **Both specs:** "is a different change from an equal-looking one", for example `expect(addition).not_to eq(described_class.new(collection, "json"))`.
  - **`removal_spec`:** the subject now removes `collection.to_a.last`, which is json.
    - `#apply` leaves `names == ["erb"]`.
    - `#to_s` is `"Removed json from rbs_collection.yaml: nothing requires it"`.
- [ ] **Step 2: Run** both specs.
  - Expected: FAIL, because Data compares by value.
  - The Removal subject change already passes. Make `RBSCollection#delete` call `gems.shift` and watch it fail, then revert.
- [ ] **Step 3: Implement** both as plain classes.
  - **RDoc examples:** each builds `collection = Gempilot::RBSCollection.new("rbs_collection.yaml")` and calls `apply`, `collection.save` and `puts`.
  - From a file that lists erb, they print `Added json to rbs_collection.yaml` and `Removed erb from rbs_collection.yaml: nothing requires it`.
  - Run both examples in a scratch directory.
- [ ] **Step 4: Run the gate.** Expected: all green.
- [ ] **Step 5: Commit** with the message "Make Addition and Removal plain commands with examples that run".

### Task 6: StdlibRequires says where it looked

**Files:**
- Modify: `lib/gempilot/stdlib_requires.rb`, `lib/gempilot/stdlib_sync.rb`, and their sigs
- Test: `spec/gempilot/stdlib_requires_spec.rb`, `spec/gempilot/stdlib_sync_spec.rb`

**Interfaces:**
- Produces: `StdlibRequires#to_s -> String`. It is `"lib/ or exe/"` with no exclude globs, and `"lib/ or exe/ outside stdlib_exclude"` with some. `#excluding?` goes.
- Changes:
  - StdlibSync's reason becomes `"no Ruby file in #{requires} requires it"`, and its `searched` method goes.
  - StdlibSync's sig takes `String` names, which is now true: only plain entries reach `RBSStdlib`, and Task 1 makes a plain entry's name a String.

- [ ] **Step 1: Write the failing tests**, tagged `:tmpdir`, with `root` set to `Pathname.pwd`.
  - **`stdlib_requires_spec`:**
    - Replace the `#excluding?` examples with two `#to_s` examples that expect the exact strings above.
    - Brace globs: with `exclude: ["lib/my_gem/{templates,generators}/**/*.rb"]`, socket required in `lib/my_gem/templates/a.rb` and `lib/my_gem/generators/b.rb`, and json required in `lib/my_gem.rb`, expect `names == ["json"]`.
  - **`stdlib_sync_spec`:**
    - "when a required library's entry carries its own settings": with `"gems:\n  - name: json\n    ignore: false\n"`, `sync.call` is empty.
    - "when a plain entry appears twice": with `"gems:\n  - name: json\n  - name: erb\n  - name: erb\n"`, expect `listed_names == ["json"]`.
- [ ] **Step 2: Run** both specs.
  - Expected: FAIL, because `to_s` is still the default `#<Gempilot::StdlibRequires ...>`.
  - The other three examples already pass. Prove each with its mutation, then revert:
    - Brace globs: drop `File::FNM_EXTGLOB`.
    - Entry with its own settings: build additions from `collection.select(&:plain?).map(&:name)`, which adds a second json.
    - Entry listed twice: make `RBSCollection#delete` raise when nothing matches.
- [ ] **Step 3: Implement.** For the `#to_s` RDoc example, use `Gempilot::StdlibRequires.new("my_gem", stdlib: Gempilot::RBSStdlib.new).to_s # => "lib/ or exe/"`.
- [ ] **Step 4: Run the gate.** Expected: all green.
- [ ] **Step 5: Commit** with the message "Let StdlibRequires say where it looked, instead of StdlibSync asking".

### Task 7: RBSTask takes a single glob, and documents retired removals

**Files:**
- Modify: `lib/gempilot/rbs_task.rb`
- Test: `spec/gempilot/rbs_task_spec.rb`

- [ ] **Step 1: Write the failing test.** Add a context "when the gem excludes one glob given as a string".
  - Subject: `described_class.new(root: Pathname.pwd, stdlib_exclude: "lib/my_gem/templates/**/*.rb")`.
  - Use the same template fixture as the existing exclude context.
  - After `invoke("rbs:stdlib")`, expect `gem_names(collection) == ["json"]`.
- [ ] **Step 2: Run** `bundle exec rspec spec/gempilot/rbs_task_spec.rb -e "one glob"`. Expected: FAIL with `NoMethodError: undefined method 'any?' for an instance of String`.
- [ ] **Step 3: Implement.**
  - Set `@stdlib_exclude = Array(stdlib_exclude)`.
  - Correct the class RDoc to say:
    - `rake setup` adds the stdlib the gem's `lib/` and `exe/` code requires;
    - it removes plain entries for stdlib that nothing requires, or that rbs has retired (such as `logger`, even when the gem requires it);
    - entries for other gems, or with a key besides `name`, stay.
- [ ] **Step 4: Run the gate.** Expected: all green.
- [ ] **Step 5: Commit** with the message "Accept a single stdlib_exclude glob, and say that rbs:stdlib removes retired entries".

### Task 8: CLAUDE.md and the spec doc say what the code does

**Files:**
- Modify: `CLAUDE.md` (the rbs bullets), `docs/superpowers/specs/2026-12-08-rbs-stdlib-sync-spec.md`

- [ ] **Step 1: Update CLAUDE.md.**
  - **Sources:** `stdlib_exclude` takes a glob or a list of globs.
  - **Sync:**
    - Delete "(no data is passed method to method)".
    - Say that `StdlibSync` calls `save` every time, and the collection writes only a changed list.
  - **Collection:**
    - `Entry` objects are values.
    - Rename `Document` to `SettingsFile`. It also raises `Invalid` for a `gems:` that is not a list of maps.
    - Malformed YAML raises `Psych::SyntaxError`, which names the file.
- [ ] **Step 2: Update the spec doc.**
  - **Lines 47–49:** the file is not written "when the list is unchanged".
  - **Lines 51–54:** the owners name `SettingsFile`, `Entry` values and the save rule.
  - **Line 62:** rbs's `YAML.load` is Psych's `safe_load` with Symbol permitted, so the read matches rbs's exactly. Delete "plus safety".
  - **Lines 65–74:**
    - `SettingsFile` is what raises.
    - Rewrite line 72: top-level scalar keys are compared by their text (`1: a` then `1: b` is refused). List or map keys, and keys inside nested maps, are not compared.
    - Add that `Psych::SyntaxError` names the file.
  - **`unit_specs`:**
    - Add `StdlibSync`, `RBSCollection`, `SettingsFile`, `Outline`, `Entry`, `Addition` and `Removal`, each with the concrete cases its spec now has.
    - Move two sets of cases here, because `rbs_task_spec` has no examples for them:
      - from line 174: logger with `ignore: true`;
      - from lines 178–184: null, false, two documents, and a repeated key.
  - **Line 143:** the harness is `rbs_task_spec`'s own `around` hook (a fresh tmpdir, chdir, an unbundled env and a fresh `Rake.application`), not spec_helper.
  - **Integration:** add the single-String `stdlib_exclude` case.
  - **Docs and cleanup sections:** describe the RBSTask RDoc from Task 7, `SettingsFile`, and the plain `Addition` and `Removal` classes.
- [ ] **Step 3: Check.**
  - Use `grep -rn` over `lib/` and `spec/` to confirm that every class, method and message the two files name exists.
  - Confirm that every case listed under `integration_specs` has an example in `rbs_task_spec`.
- [ ] **Step 4: Commit** with the message "Make CLAUDE.md and the rbs:stdlib spec match the code".

### Task 9 (optional): RBSStdlib names require paths, and StdlibRequires becomes GemRequires

This is the larger change I said you should decide on. Drop it to keep the PR smaller. Without it, `StdlibSync` keeps two stdlib sources that must agree: its own, and the one inside `StdlibRequires`.

**Files:**
- Rename with `git mv`: `lib/gempilot/stdlib_requires.rb` → `gem_requires.rb`, along with its sig and its spec
- Modify: `lib/gempilot/rbs_stdlib.rb`, `lib/gempilot/stdlib_sync.rb`, `lib/gempilot/rbs_task.rb`, their sigs, `CLAUDE.md`, and the spec doc
- Test: `spec/gempilot/rbs_stdlib_spec.rb`, `spec/gempilot/gem_requires_spec.rb`

**Interfaces:**
- **`RBSStdlib#library_for(String path) -> String?`** is today's `StdlibRequires#library_name`, with the same candidate order:
  1. `Gem.find_default_spec`
  2. `Gem::Specification.find_by_path`
  3. the hyphenated prefixes, longest first
  4. the first path segment

  It returns the first candidate that `include?` accepts.
- **`GemRequires.new(root, exclude: [])`** takes no `stdlib:`.
  - `#paths -> Array[String]` returns each literal require path once, sorted.
  - `#to_s` is the same as in Task 6.
  - It raises `GemRequires::ParseError`.
- **`StdlibSync`** keeps its signature. `required` becomes `requires.paths.filter_map { stdlib.library_for(it) }.uniq.sort`.
- **`RBSTask`** builds `GemRequires.new(root, exclude: stdlib_exclude)`.
- **`RBSStdlib::_Membership`** is removed from the sig.

- [ ] **Step 1: Write the failing tests.**
  - **`rbs_stdlib_spec`, `#library_for`:** one example per row of the path → name table at spec doc lines 25–44, plus `"my_gem/version"` → `nil`. Move these from the naming examples in `stdlib_requires_spec`.
  - **`gem_requires_spec`:** `git mv` `stdlib_requires_spec.rb` to this name.
    - Its examples now assert `paths`: for example `require "io/console"` → `["io/console"]`, and `require "rake"` → `["rake"]`.
    - Drop "uses the stdlib list it is given".
    - Keep the parse-error, exclude, `exe/`, shebang and directory examples, asserting paths.
- [ ] **Step 2: Run** both specs. Expected: FAIL, because `library_for` is undefined and `GemRequires` is an uninitialized constant.
- [ ] **Step 3: Implement.**
  - Update the RDoc and sigs.
  - In CLAUDE.md, update the Sources and Names bullets.
  - In the spec doc, update:
    - the "library name" term;
    - `unit_specs` for `RBSStdlib` and `GemRequires`;
    - the `ParseError` name;
    - line 88: there is one `RBSStdlib`, and only `StdlibSync` holds it.
- [ ] **Step 4: Run the gate.** Expected: all green, with `rbs_task_spec` unchanged.
- [ ] **Step 5: Commit** with the message "Name require paths in RBSStdlib so StdlibSync holds the only stdlib".

## Finish

- [ ] Run each of these, one at a time, and confirm it passes: `bundle exec rspec`, `bundle exec rake test`, `bundle exec rubocop`, `bundle exec rake rbs:validate`, and Task 3's consumer check.
- [ ] Run `git fetch`, confirm PR #32 is open and that `origin/master` is an ancestor of HEAD, then `git push`.
- [ ] Update the PR body for these changes, ending it with `https://claude.ai/code/session_01NVL7F8qtqLFKtHbj3c5Ske`. Open the PR page in the browser and watch CI until it is green.

## Not in this plan

- **Merging `reason_to_remove` into `removal`.** Each branch of `reason_to_remove` already pairs a rule with its reason. Merging the two would mean building the `Removal` in both branches.
- **Dropping the `begin` in the `settings` memo and the `@outline` memo.** These memos let `SettingsFile` reach its text and outline by delegation instead of passing `text` from method to method. Without `@outline`, the YAML would be parsed four times.
- **Naming the failing entry's position in the not-a-map message.** The message already shows the entry's value.
- **`String?` sigs for `retired?` and `include?`.** After Task 1, only plain entries reach `RBSStdlib`, and a plain entry's name is always a String.
