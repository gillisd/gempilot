# rbs:stdlib Slim-Down Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make PR #32 (`rbs:stdlib`) smaller and safer: write `rbs_collection.yaml` whole instead of editing its text, stop removing entries on every `rake setup`, survive rbs changing its internals, and land as reviewable pieces.

**Architecture:** The sync rule (`GemRequires` → `RBSStdlib` → `StdlibSync` → `RBSCollection`) stays. The text-editing layer under `RBSCollection` (`GemsEdit`, `TextLines`, `FileText`) is deleted and `SettingsFile#write` goes back to `YAML.dump`, which is what `master` does today. Removing stdlib that nothing requires moves from `rbs:stdlib` to an explicit `rbs:stdlib:prune` task. `RBSStdlib` becomes the only place that touches rbs's undocumented API and fails with one named error when that API is missing.

**Tech Stack:** Ruby >= 4.0, Rake, Prism, Psych, RSpec, rbs (4.3.0 in the bundle; 3.9.5 in `tmp/rbs3`), RuboCop.

**Spec:** `docs/superpowers/specs/2026-12-08-rbs-stdlib-sync-spec.md`, as amended by the Decisions table below. Task 5 brings the spec into line with them.

**Base:** work on a new branch `rbs-stdlib-slim` cut from `rbs-default-gems-sync` at `91a723b`. Do not push it or touch PR #32 until Task 6's approval step.

## Decisions (the owner should veto any of these before execution)

| # | Problem in PR #32 | Decision |
|---|---|---|
| D1 | About 1,400 lines (code, signatures, specs) exist only to edit the YAML text in place and keep comments | Delete that layer. A write dumps the settings whole with `YAML.dump`. Comments are lost on a write, exactly as on `master`. A file that needs no change is still never written. |
| D2 | `rake setup` removes any plain stdlib entry no literal `require` names, so a hand-added entry for a dynamically loaded library is removed again on every run | `rbs:stdlib` adds, de-duplicates and removes only what rbs retired. Removing unrequired stdlib happens only in a new `rbs:stdlib:prune` task. |
| D3 | `RBSStdlib` reads `LockfileGenerator::ALUMNI_STDLIBS` and `Sources::Stdlib#has?`, neither a documented API; a rename raises `NameError` inside `rake setup` | `RBSStdlib` raises `RBSStdlib::Unsupported` naming the rbs version and the missing constant. `RBSTask` prints a warning and skips the sync, so `rake setup` still installs the collection. |
| D4 | The specs use `json` as "a stdlib library". rbs `main` (4.4.0.pre.3) has already added `json` and `tsort` to `ALUMNI_STDLIBS`, so the suite breaks when 4.4 ships | `StdlibSync`'s spec uses a fixed in-spec stdlib. Specs that must use the real rbs use only libraries rbs lists in `NONGEM_STDLIBS`, which cannot become gems. |
| D5 | One PR, 59 commits, three unrelated concerns | Land two PRs: the `rbs:validate` fixes first, then the feature as a short series of commits. |

## Global Constraints

- Ruby `>= 4.0`. Double-quoted strings, `it` block parameter, trailing commas, as `.rubocop.yml` enforces. `bundle exec rubocop` must stay clean.
- Every `rescue` and `ensure` sits inside an explicit `begin ... end`; never attach one to a `def` or `do` body.
- New tests are RSpec under `spec/`. Never add to `test/` (legacy Minitest).
- Never shell out directly in code or specs; use `Gempilot::Shell`.
- RDoc is user documentation: one or two plain sentences, then a real example with its output.
- `sig/` names nothing outside rbs core and the stdlib `sig/manifest.yaml` declares (`pathname`). No `Forwardable`. Prism and Psych node types are `untyped`.
- Every class changed here has a matching `sig/gempilot/**/*.rbs`; change both in the same commit. Deleting a class deletes its `.rbs` and its spec.
- Messages already pinned by specs stay word for word unless a step changes them: `Added json to rbs_collection.yaml`, `Removed erb from rbs_collection.yaml: no Ruby file in lib/ or exe/ requires it`, `Removed logger from rbs_collection.yaml: rbs no longer ships it as stdlib`, `Removed 1 repeated json entry from rbs_collection.yaml`.
- Full check before every commit: `bundle exec rspec && bundle exec rake test && bundle exec rubocop && bundle exec rake rbs:validate`.

## Review Focus

1. **A file with comments that needs a change.** The comments go; every other setting and every `gems:` entry survives, and a file that needs no change stays byte for byte. Pinned in Task 1, Steps 1 and 3.
2. **A library loaded without a literal `require`, listed by hand.** It must still be listed after `rake setup`, however many times it runs. Pinned in Task 2, Step 1.
3. **rbs retires a library the gem requires (`json` in rbs 4.4).** One run removes it with rbs's reason; the next run changes nothing, with no add-then-remove loop. Pinned in Task 3, Step 1.
4. **An rbs whose internals moved.** `rake setup` warns, skips the sync and still installs the collection. Pinned in Task 4, Steps 1 and 4.
5. **A non-ASCII setting under a non-UTF-8 locale.** The rewritten file reads back to the same settings in that locale, or the write is refused with `RBSCollection::Invalid` and the file is untouched. Pinned in Task 1, Step 5.

---

### Task 1: Write `rbs_collection.yaml` whole (D1)

**Files:**
- Delete: `lib/gempilot/rbs_collection/gems_edit.rb`, `text_lines.rb`, `file_text.rb`; their three `sig/gempilot/rbs_collection/*.rbs`; their three `spec/gempilot/rbs_collection/*_spec.rb`
- Modify: `lib/gempilot/rbs_collection/settings_text.rb`, `settings_file.rb`, `outline.rb`, and their `.rbs`
- Modify: `lib/gempilot/rbs_collection.rb` (RDoc on `#save` only)
- Test: `spec/gempilot/rbs_collection/settings_text_spec.rb`, `settings_file_spec.rb`, `outline_spec.rb`, `spec/gempilot/rbs_task_spec.rb`

**Interfaces:**
- Consumes: nothing from other tasks.
- Produces:
  - `SettingsText#with_gems(list) -> SettingsText`: the settings with `list` as `gems:`, as `YAML.dump` writes them. `#rewritten_with_gems` and the protected `#reads_as?` are removed.
  - `SettingsText#gems` and `#to_s`: unchanged.
  - `Outline#document_count`, `#repeated_keys`, `#ordered_map_tags`: unchanged. `#find_setting` and `#settings_column` are removed, and `Outline` no longer builds a `TextLines`.
  - `SettingsFile#write(gems:) -> SettingsFile`, `#gems`, `#name`: same signatures.
  - Every `RBSCollection::Invalid` message and every refusal in `SettingsText` stays.

- [ ] **Step 1: Replace the `#with_gems` examples in `settings_text_spec.rb`**

Delete the eight contexts under `describe "#with_gems"` (lines 69–131) and the whole `describe "#rewritten_with_gems"`. Keep "with a gems list that is not a list". Add:

```ruby
describe "#with_gems" do
  subject(:rewritten) { text.with_gems([{ "name" => "json" }]).to_s }

  let(:text) do
    described_class.new("# note\npath: .gem_rbs_collection # where\ngems:\n  - name: erb\n", filename: "rbs_collection.yaml")
  end

  it "gives the new list beside the other settings" do
    expect(YAML.safe_load(rewritten)).to eq("path" => ".gem_rbs_collection", "gems" => [{ "name" => "json" }])
  end

  it "drops the comments" do
    expect(rewritten).not_to include("#")
  end

  it "keeps a symbol setting a symbol" do
    symbols = described_class.new("path: :here\ngems: []\n", filename: "rbs_collection.yaml")
    expect(YAML.safe_load(symbols.with_gems([]).to_s, permitted_classes: [Symbol])).to include("path" => :here)
  end
end
```

- [ ] **Step 2: Run it and see the comment example fail**

Run: `bundle exec rspec spec/gempilot/rbs_collection/settings_text_spec.rb`
Expected: FAIL on "drops the comments" (the text still holds `# note`).

- [ ] **Step 3: Update the write examples in `settings_file_spec.rb` and `rbs_task_spec.rb`**

In `settings_file_spec.rb` `describe "#write"`:
- Replace "keeps the file's comments" with:

```ruby
it "writes the settings without the file's comments" do
  settings_file.write(gems: [json])
  expect(read(file)).not_to include("Keep this comment")
end
```

- Delete "keeps a byte order mark before a comment, which rbs reads past".
- Keep unchanged: "replaces the gems list and keeps the other settings", "leaves later reads the gems list it wrote", "keeps none of the objects it was given", "returns the file", "writes the file in place, keeping its inode", and the contexts for a read-only file, a hard link, a symlink and a symbol setting.
- Delete the six encoding contexts (lines 311–399); Step 5 replaces them.

In `rbs_task_spec.rb`:
- Line 258, "keeps every line init wrote, comments included, and lists the stdlib after them" becomes "keeps every setting init wrote and lists the stdlib": compare `YAML.load_file(collection)` with what `rbs collection init` wrote, loaded, merged with `"gems" => [{ "name" => "json" }]`.
- Line 307–311, the unchanged-file example, stays exactly as it is. It pins Review Focus 1.

- [ ] **Step 4: Implement**

- `SettingsText#with_gems(list)`: `self.class.new(YAML.dump(settings.merge("gems" => list)), filename:)`. Remove `rewritten_with_gems`, `reads_as?`, `edit_gems`.
- `Outline`: remove `find_setting`, `settings_column`, `@lines` and the `lines` reader.
- `SettingsFile`: read with `path.read`, as rbs's `Config.from_path` does; write with `path.write` (it truncates the same inode, so links and ownership stay). Remove every use of `FileText`.
- Delete the nine files listed above.
- In `outline_spec.rb` delete `describe "#find_setting"` and `describe "#settings_column"`.

- [ ] **Step 5: Pin the encoding rule, then implement it in `SettingsFile`**

Rule: a text that is not valid in the encoding Ruby read it in is taken as UTF-8; if it is not valid UTF-8 either, raise `Invalid` with `"#{path}: the file is not text in #{Encoding.default_external} or UTF-8"`. A write encodes the dumped text to the encoding the text was read in; when a character has no place in that encoding, raise `Invalid` with `"#{path}: the settings can't be written in #{encoding}: run rake under a UTF-8 locale"` and leave the file as it was.

Add to `settings_file_spec.rb`, setting `Encoding.default_external` with the helper the deleted contexts used:

```ruby
context "when Ruby reads files as US-ASCII and the file holds UTF-8" do
  before { file.binwrite("path: caf\u00E9\ngems: []\n".b) }

  it "reads and writes the setting as UTF-8" do
    settings_file.write(gems: [json])
    expect(YAML.safe_load(file.read(encoding: "UTF-8"))).to include("path" => "caf\u00E9")
  end
end

context "when Ruby reads files as ISO-8859-1 and the file is in it" do
  before { file.binwrite("path: caf\xE9\ngems: []\n".b) }

  it "writes the setting back in ISO-8859-1" do
    settings_file.write(gems: [json])
    expect(file.read(encoding: "ISO-8859-1").encode("UTF-8")).to include("caf\u00E9")
  end
end

context "when Ruby reads files as US-ASCII and the bytes are not UTF-8 either" do
  before { file.binwrite("path: caf\xE9\ngems: []\n".b) }

  it "refuses the file" do
    expect { settings_file.gems }.to raise_error(Gempilot::RBSCollection::Invalid, /is not text in US-ASCII or UTF-8/)
  end

  it "leaves the file as it was" do
    expect { settings_file.write(gems: [json]) }.to raise_error(Gempilot::RBSCollection::Invalid)
      .and(not_change { file.binread })
  end
end
```

(If the suite has no `not_change` matcher, define it once in `spec/spec_helper.rb` with `RSpec::Matchers.define_negated_matcher :not_change, :change`.)

- [ ] **Step 6: Run the full check**

Run: `bundle exec rspec && bundle exec rake test && bundle exec rubocop && bundle exec rake rbs:validate`
Expected: all pass. `git grep -n "GemsEdit\|TextLines\|FileText\|find_setting\|settings_column\|rewritten_with_gems" -- lib sig spec` prints nothing.

- [ ] **Step 7: Commit**

```bash
git add -A lib sig spec
git commit -m "Write rbs_collection.yaml whole with YAML.dump, as master does, instead of editing its text"
```

---

### Task 2: Remove unrequired stdlib only on request (D2)

**Files:**
- Modify: `lib/gempilot/stdlib_sync.rb`, `lib/gempilot/rbs_task.rb`, and their `.rbs`
- Test: `spec/gempilot/stdlib_sync_spec.rb`, `spec/gempilot/rbs_task_spec.rb`

**Interfaces:**
- Consumes: nothing from other tasks.
- Produces:
  - `StdlibSync.new(collection, requires:, stdlib:, prune: false)`. `#call -> Array[Addition | Removal | Deduplication]` as before. With `prune: false` a `Removal` is made only for a library `stdlib.retired?`. With `prune: true` it is also made for stdlib nothing requires.
  - Rake task `rbs:stdlib:prune`, prerequisite `rbs:collection:init`, description `"Remove stdlib from rbs_collection.yaml that the gem's code no longer requires"`. It runs the same sync with `prune: true` and prints each change.
  - `rbs:stdlib` and `rbs:setup` run the sync with `prune: false`.

- [ ] **Step 1: Change the examples in `stdlib_sync_spec.rb`**

Add `let(:prune) { false }` and build the subject with `prune:`. Then:

- Context "when a plain entry names stdlib nothing requires" (line 51) becomes:

```ruby
context "when a plain entry names stdlib nothing requires" do
  before { file.write("gems:\n  - name: json\n  - name: erb\n") }

  it "reports no change" do
    expect(sync.call).to eq([])
  end

  it "still lists the entry after two calls" do
    2.times { sync.call }
    expect(listed_names).to eq(%w[json erb])
  end

  context "when pruning" do
    let(:prune) { true }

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
end
```

- Contexts at lines 66 ("excludes files"), 124 ("a plain entry appears twice") and 201 ("both adds and removes") get `let(:prune) { true }`; their expectations stay.
- The retired context (line 78) stays without `prune`: retired entries are still removed by default.

- [ ] **Step 2: Run and see the two new default examples fail**

Run: `bundle exec rspec spec/gempilot/stdlib_sync_spec.rb`
Expected: FAIL on "reports no change" and "still lists the entry after two calls".

- [ ] **Step 3: Implement `prune:` in `StdlibSync`**

In `reason_to_remove`, the "no Ruby file in … requires it" branch applies only when `prune`. Update the class RDoc example to show both runs.

- [ ] **Step 4: Add the rake task examples in `rbs_task_spec.rb`**

- Add `"rbs:stdlib:prune"` to the names "task definitions" checks.
- The contexts at lines 266–290 (output line 285) and 458–510 (output line 496) invoke `rbs:stdlib:prune` instead of `rbs:stdlib`.
- Add under `describe "rbs:stdlib"`:

```ruby
context "when the collection lists stdlib the gem does not require" do
  before { collection.write("gems:\n  - name: json\n  - name: erb\n") }

  it "keeps the entry" do
    invoke("rbs:stdlib")
    expect(gem_names(collection)).to eq(%w[json erb])
  end

  it "prints nothing" do
    expect { invoke("rbs:stdlib") }.not_to output.to_stdout
  end
end
```

- [ ] **Step 5: Implement the task in `RBSTask`**

`sync_stdlib(prune: false)` passes `prune:` to `StdlibSync.new`. Define the task inside `namespace(:stdlib)` within `namespace :rbs`, next to the existing `task(stdlib: …)`. Change the class RDoc: `rake setup` adds what is missing and removes what rbs retired; `rake rbs:stdlib:prune` removes stdlib nothing requires.

- [ ] **Step 6: Run the full check, then commit**

Run: `bundle exec rspec && bundle exec rake test && bundle exec rubocop && bundle exec rake rbs:validate`
Expected: all pass.

```bash
git add lib sig spec
git commit -m "Remove stdlib nothing requires only in rbs:stdlib:prune, so rake setup keeps hand-added entries"
```

---

### Task 3: Specs that do not depend on what rbs retires next (D4)

**Files:**
- Create: `spec/support/fixed_stdlib.rb`
- Modify: `spec/gempilot/stdlib_sync_spec.rb`, `spec/gempilot/rbs_task_spec.rb`, `spec/gempilot/rbs_stdlib_spec.rb`

**Interfaces:**
- Consumes: `StdlibSync.new(collection, requires:, stdlib:, prune:)` from Task 2. `stdlib` needs only `include?(name)`, `retired?(name)` and `resolve(path)`.
- Produces: `FixedStdlib.new(libraries:, retired: [])` for specs, with those three methods. `resolve(path)` returns the first of `path.tr("/", "-")` and the path's first segment that `include?`, else `nil`. `include?` is false for a retired name.

- [ ] **Step 1: Write the retirement example against `FixedStdlib`**

In `stdlib_sync_spec.rb` set `let(:stdlib) { FixedStdlib.new(libraries: %w[json erb socket io-console], retired:) }` and `let(:retired) { ["logger"] }`. Add:

```ruby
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
```

- [ ] **Step 2: Run it**

Run: `bundle exec rspec spec/gempilot/stdlib_sync_spec.rb`
Expected: FAIL with `uninitialized constant FixedStdlib`.

- [ ] **Step 3: Write `spec/support/fixed_stdlib.rb`** to the interface above, and make sure `spec_helper.rb` loads `spec/support`.

Run: `bundle exec rspec spec/gempilot/stdlib_sync_spec.rb`
Expected: PASS, with no example in the file calling `Gempilot::RBSStdlib.new`.

- [ ] **Step 4: Change the sample libraries in the two specs that use the real rbs**

In `rbs_task_spec.rb` and `rbs_stdlib_spec.rb`, an example that needs "some stdlib library" uses a name from `RBS::Collection::Config::LockfileGenerator::NONGEM_STDLIBS`: `socket` as the required one, `monitor` as a second, `objspace` as the one nothing requires. `write_gem` writes `require "socket"`. `logger` stays the retired sample. Examples whose point is a RubyGems-named library (`io/console`, `net/https`, `optionparser`, `cgi/escape`) keep theirs. Update expected output lines to match (`Added socket to rbs_collection.yaml`).

- [ ] **Step 5: Verify and commit**

Run: `git grep -n 'json' -- spec/gempilot/rbs_task_spec.rb spec/gempilot/rbs_stdlib_spec.rb`
Expected: only error-message text such as `"- name: json"` inside `Invalid` messages, which the Global Constraints pin.

Run: `bundle exec rspec`
Expected: PASS.

```bash
git add spec
git commit -m "Keep the rbs:stdlib specs passing when rbs retires json, as rbs 4.4 does"
```

---

### Task 4: One named failure when rbs's internals move (D3)

**Files:**
- Modify: `lib/gempilot/rbs_stdlib.rb`, `lib/gempilot/rbs_task.rb`, and their `.rbs`
- Create: `spec/gempilot/rbs_contract_spec.rb`
- Test: `spec/gempilot/rbs_stdlib_spec.rb`, `spec/gempilot/rbs_task_spec.rb`

**Interfaces:**
- Consumes: `RBSTask#sync_stdlib(prune:)` from Task 2.
- Produces:
  - `Gempilot::RBSStdlib::Unsupported < StandardError`, raised by `include?`, `retired?` and `resolve` with the message `"rbs #{RBS::VERSION} has no #{name}, which rbs:stdlib reads to tell what is stdlib"`, where `name` is `RBS::Collection::Config::LockfileGenerator::ALUMNI_STDLIBS` or `RBS::Collection::Sources::Stdlib#has?`.
  - `RBSTask` prints `"Skipped rbs:stdlib: #{message}"` to stderr and returns, for both `rbs:stdlib` and `rbs:stdlib:prune`.

- [ ] **Step 1: Write the failing examples in `rbs_stdlib_spec.rb`**

```ruby
describe "with an rbs that lacks what it reads" do
  before { require "rbs" }

  it "names the missing retirement list" do
    hide_const("RBS::Collection::Config::LockfileGenerator::ALUMNI_STDLIBS")
    expect { described_class.new.retired?("logger") }.to raise_error(
      described_class::Unsupported,
      "rbs #{RBS::VERSION} has no RBS::Collection::Config::LockfileGenerator::ALUMNI_STDLIBS, " \
      "which rbs:stdlib reads to tell what is stdlib",
    )
  end

  it "names the missing stdlib source" do
    hide_const("RBS::Collection::Sources::Stdlib")
    expect { described_class.new.include?("socket") }.to raise_error(
      described_class::Unsupported, /has no RBS::Collection::Sources::Stdlib#has\?/
    )
  end
end
```

- [ ] **Step 2: Run them**

Run: `bundle exec rspec spec/gempilot/rbs_stdlib_spec.rb`
Expected: FAIL with `NameError` (uninitialized constant) in both.

- [ ] **Step 3: Implement in `RBSStdlib`**

Check with `defined?` and `respond_to?(:has?)` inside the two private readers (`stdlib_source`, `retired_names`) and raise `Unsupported`. No `rescue NameError`.

- [ ] **Step 4: Write the task example in `rbs_task_spec.rb`, then implement the skip**

```ruby
context "when the bundle's rbs lacks what rbs:stdlib reads" do
  before do
    require "rbs"
    hide_const("RBS::Collection::Config::LockfileGenerator::ALUMNI_STDLIBS")
    collection.write("gems: []\n")
  end

  it "says it skipped the sync" do
    expect { invoke("rbs:stdlib") }.to output(/\ASkipped rbs:stdlib: rbs .* has no .*ALUMNI_STDLIBS/).to_stderr
  end

  it "leaves the file as it was" do
    invoke("rbs:stdlib")
    expect(collection.read).to eq("gems: []\n")
  end
end
```

Implement in `RBSTask#sync_stdlib` with `begin … rescue RBSStdlib::Unsupported => e … end` and `warn`.

- [ ] **Step 5: Write `spec/gempilot/rbs_contract_spec.rb`**

It states what gempilot reads from rbs, so a failure after an rbs upgrade points at the cause:

```ruby
RSpec.describe "what rbs:stdlib reads from rbs" do
  before { require "rbs" }

  it "finds the retirement list as names" do
    expect(RBS::Collection::Config::LockfileGenerator::ALUMNI_STDLIBS.keys).to include("logger").and all(be_a(String))
  end

  it "finds a stdlib library by name" do
    expect(RBS::Collection::Sources::Stdlib.instance.has?("socket", nil)).to be_truthy
  end

  it "finds no library it does not ship" do
    expect(RBS::Collection::Sources::Stdlib.instance.has?("rake", nil)).to be_falsy
  end
end
```

- [ ] **Step 6: Run the full check, then commit**

Run: `bundle exec rspec && bundle exec rake test && bundle exec rubocop && bundle exec rake rbs:validate`
Expected: all pass.

```bash
git add lib sig spec
git commit -m "Skip rbs:stdlib with a named warning when rbs lacks what it reads, instead of failing rake setup"
```

---

### Task 5: Bring the documents into line

**Files:**
- Modify: `docs/superpowers/specs/2026-12-08-rbs-stdlib-sync-spec.md`, `CLAUDE.md`, `lib/gempilot/rbs_task.rb` (class RDoc), `lib/gempilot/rbs_collection.rb` (RDoc on `#save`)

**Interfaces:**
- Consumes: the behavior of Tasks 1, 2 and 4.
- Produces: nothing other tasks use.

- [ ] **Step 1: Spec skeleton.** Replace the "Storage" paragraph (from line 48) with: the file is written whole with `YAML.dump` when the `gems:` list changes and not written otherwise; comments are lost on a write. Remove the skeleton blocks for `GemsEdit`, `TextLines`, `FileText`, `Outline#find_setting` and `Outline#settings_column`. Add blocks for `prune:`, `rbs:stdlib:prune` and `RBSStdlib::Unsupported`, using the example descriptions from Tasks 2 and 4.
- [ ] **Step 2: `CLAUDE.md`.** In the `RBSTask` bullet: add `rbs:stdlib:prune`; in "Sync" say unrequired stdlib is removed only when pruning; rewrite "Collection" to describe a whole-file `YAML.dump` write and drop every mention of `FileText`, `GemsEdit`, `TextLines`; add `RBSStdlib::Unsupported` and the skip to "Membership".
- [ ] **Step 3: RDoc.** `RBSTask`'s class comment no longer says comments are kept. `RBSCollection#save` says the file is written whole.
- [ ] **Step 4: Verify.**

Run: `git grep -n "GemsEdit\|TextLines\|FileText\|comments included" -- . ':!docs/superpowers/plans'`
Expected: no output.

- [ ] **Step 5: Commit.**

```bash
git add docs CLAUDE.md lib
git commit -m "Describe rbs:stdlib as it now works: whole-file writes, pruning on request, a named skip"
```

---

### Task 6: Land it as two reviewable PRs (D5)

**Files:** no source changes; new branches only.

**Interfaces:**
- Consumes: branch `rbs-stdlib-slim` with Tasks 1–5 committed and the full check passing.
- Produces: local branches `rbs-validate-fixes` and `rbs-stdlib-sync`, both cut from `origin/master`.

- [ ] **Step 1: Build `rbs-validate-fixes` from `origin/master`** with only what keeps `rbs:validate` passing, taken from `rbs-stdlib-slim` with `git checkout rbs-stdlib-slim -- <path>`: `sig/manifest.yaml`, `spec/signatures_spec.rb`, `rbs_collection.lock.yaml`, and the `tmp/` exclusion in `.rubocop.yml`. One commit: `Keep rbs:validate passing under rbs 3.9 and rbs 4.3`.

Run: `bundle exec rspec spec/signatures_spec.rb && bundle exec rake rbs:validate && bundle exec rubocop`
Expected: all pass on this branch alone. If `signatures_spec` fails here because `master`'s `sig/` needs more than `pathname`, stop and report which signature; do not pull feature code into this branch.

- [ ] **Step 2: Build `rbs-stdlib-sync` from `rbs-validate-fixes`** as six commits, each passing the full check, with files taken from `rbs-stdlib-slim`:
  1. `GemRequires` (lib, sig, spec)
  2. `RBSStdlib`, `rbs_contract_spec.rb`, `spec/support/fixed_stdlib.rb`
  3. `RBSCollection`, `Entry`, `SettingsFile`, `SettingsText`, `Outline`
  4. `StdlibSync`, `Addition`, `Removal`, `Deduplication`
  5. `RBSTask` wiring, removal of `Rubygems::Env`, the repo's own `rbs_collection.yaml`
  6. `CLAUDE.md` and `docs/superpowers/`

- [ ] **Step 3: Prove nothing was lost.**

Run: `git diff rbs-stdlib-slim rbs-stdlib-sync --stat`
Expected: no output.

Run: `git diff --shortstat origin/master...rbs-stdlib-sync`
Expected: well under PR #32's 5,970 insertions; record the number for the PR description.

- [ ] **Step 4: Stop and ask the owner before anything leaves this machine.** Pushing the two branches, opening two PRs, and closing or retargeting PR #32 all need an explicit yes. Offer the two PR descriptions as drafts; the feature PR's description must state D1 (comments are lost on a write, as on `master`) and D2 (`rbs:stdlib:prune`) in its first lines.
