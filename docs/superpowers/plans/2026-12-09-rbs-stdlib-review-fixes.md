# rbs:stdlib Review Fixes Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the review findings on PR #32. After the fixes, `rbs:stdlib` must not:
- accept a file that rbs will choke on,
- lose YAML content without saying so,
- miss the requires in `.rake` files,
- block `rake setup` on a `.rb` template it cannot parse,
- describe itself as doing more than it does.

**Architecture:** The same three classes, with these changes:
- `RBSCollection` validates the raw YAML stream before it loads it.
- `StdlibRequires` scans `.rake` files, accepts more Ruby shebangs, and skips the files an `exclude:` glob matches.
- `RBSTask` passes `stdlib_exclude:` through to `StdlibRequires`.

The docs are updated to say exactly what is kept and removed.

**Tech Stack:** Ruby 4.0, Psych (`Psych.parse_stream`), Prism, rbs 4.2.0, RSpec.

**Spec:** `docs/superpowers/specs/2026-12-08-rbs-stdlib-sync-spec.md` (Task 4 amends it to match).

## Global Constraints

- New tests are RSpec only, in `spec/`. Declare the object under test with `subject`, use Pathname, and read files with `FileHelpers#read`.
- Never shell out directly. Never stub the shell.
- Every `rescue` sits inside an explicit `begin ... end`.
- RDoc is one or two plain sentences, then a real example with its output.
- Invalid-file messages keep the form `"<path>: <problem>, got <value.inspect>"`, and each problem text is a private constant.
- Commits end with `Claude-Session: https://claude.ai/code/session_01NVL7F8qtqLFKtHbj3c5Ske`.
- Done means all of these pass: `bundle exec rspec`, `bundle exec rake test`, `bundle exec rubocop` and `bundle exec rake rbs:validate`.

## Review Focus

1. **`exe/` file with no shebang:** an `exe/` script without a shebang is still skipped. The removal message must not claim that a file which does require the library doesn't. The wording "no Ruby file in lib/ or exe/ requires it" is tested in Task 3.
2. **Excluded file:** a file that `stdlib_exclude` matches must not raise, even when it holds a syntax error. Tested in Task 2.
3. **Duplicate `gems:` key or second YAML document:** must raise, not drop content. Tested in Task 1.
4. **Retired library entry with its own settings** (`{name: logger, ignore: true}`): must be kept. Tested in Task 1.
5. **Require that only RubyGems can name** (`net/https` → `net-http`, `optionparser` → `optparse`): must still be found. Tested in Task 2.

---

### Task 1: RBSCollection rejects files rbs can't use and stops dropping content silently

**Files:**
- Modify: `lib/gempilot/rbs_collection.rb`, `sig/gempilot/rbs_collection.rbs`
- Create: `spec/gempilot/rbs_collection_spec.rb`
- Modify: `spec/gempilot/rbs_task_spec.rb:363-370` (the "when the collection is empty" context)

**Interfaces:**
- Produces: two new private constants.
  - `EMPTY = "the file is empty: delete it so rbs collection init writes a fresh one"`
  - `MANY_DOCUMENTS = "the file must hold one YAML document"`
  - `DUPLICATE_KEYS = "each setting must appear once"`
- Unchanged: the signature `sync_stdlib(required, stdlib:) -> [added, removed]`.

- [ ] **Step 1: Write the failing unit spec.**
  - Use `subject(:collection) { described_class.new(file) }`, `let(:file) { Pathname(Dir.mktmpdir) / "rbs_collection.yaml" }` and `let(:stdlib) { Gempilot::RBSStdlib.new }`.
  - Write a helper `sync(required = ["json"]) = collection.sync_stdlib(required, stdlib:)`.

  These are the examples:
  - **Empty file:** `""` raises `Invalid` with the message `"#{file}: the file is empty: delete it so rbs collection init writes a fresh one, got nil"`.
  - **Null and false:** `"--- null\n"` and `"--- false\n"` raise `Invalid` with the message ending `got nil` and `got false`.
  - **Second document:** `"gems: []\n---\nfoo: 1\n"` raises `Invalid` with the message `"#{file}: the file must hold one YAML document, got 2"`.
  - **Duplicate key:** `"gems:\n- name: steep\ngems:\n- name: erb\n"` raises `Invalid` with the message `"#{file}: each setting must appear once, got [\"gems\"]"`.
  - **Retired library with settings:** `"gems:\n  - name: logger\n    ignore: true\n"` with required `[]` returns `[[], []]`, and the file bytes are unchanged.
  - **Order of added names:** `"gems: []\n"` with required `%w[io-console json socket]` returns `[%w[io-console json socket], []]`, and the file lists them in that order.
  - **Moved over from the task spec:** `"gems:\n  - name: erb\n"` with required `["json"]` returns `[["json"], ["erb"]]`.

- [ ] **Step 2: Run the spec and see it fail.**
  Run `bundle exec rspec spec/gempilot/rbs_collection_spec.rb`.
  Expected: the empty, null, false, second-document and duplicate-key examples fail. The retired-with-settings, order and erb examples pass, because they pin behaviour that already works.

- [ ] **Step 3: Change `load` in `lib/gempilot/rbs_collection.rb`.**
  - Read the stream once with `Psych.parse_stream(file.read, filename: file.to_s)`.
  - More than one document raises `MANY_DOCUMENTS`, with the count as the value.
  - Check for repeated keys only when the root is a `Psych::Nodes::Mapping`. An empty file has no documents, and a list root still gets the `NOT_A_MAP` error.
  - The keys of the root mapping are its `children.each_slice(2).map { it.first.value }`. Keys that repeat raise `DUPLICATE_KEYS`, with the repeated keys as the value.
  - Then load with `YAML.safe_load(text, filename: file.to_s)`. A `nil` or `false` result raises `EMPTY`, with that value. Anything else that isn't a Hash raises `NOT_A_MAP`, as now.
  - Split this into small private methods so rubocop stays clean, and add each new method to the sig.

- [ ] **Step 4: Update the task spec.**
  In `spec/gempilot/rbs_task_spec.rb`, change the "when the collection is empty" context to expect `Gempilot::RBSCollection::Invalid` with the `EMPTY` message.
  Run `bundle exec rspec spec/gempilot/rbs_collection_spec.rb spec/gempilot/rbs_task_spec.rb`. Expected: all pass.

- [ ] **Step 5: Commit.**
  The message is "Reject a collection file rbs can't use instead of losing its content".

### Task 2: StdlibRequires scans what Ruby loads, and skips what the user excludes

**Files:**
- Modify: `lib/gempilot/stdlib_requires.rb`, `sig/gempilot/stdlib_requires.rbs`, `spec/gempilot/stdlib_requires_spec.rb`

**Interfaces:**
- Produces: `StdlibRequires.new(root, stdlib:, exclude: [])`.
  - `exclude` is a list of glob patterns, relative to `root`.
  - A file is excluded when `File.fnmatch?(pattern, relative_path, File::FNM_PATHNAME | File::FNM_EXTGLOB)` matches it.

- [ ] **Step 1: Write the failing examples in `stdlib_requires_spec.rb`.**
  - **`.rake` file:** a `.rake` file in `lib/` is scanned. `lib/my_gem/tasks/release.rake` with `require "socket"`, plus `lib/my_gem.rb` with `require "json"`, gives `%w[json socket]`.
  - **Direct shebang:** `exe/my_gem` with `"#!/usr/bin/ruby -w\nrequire \"optparse\"\n"` gives `["optparse"]`.
  - **Versioned shebang:** `exe/my_gem` with `"#!/usr/bin/env ruby3.4\nrequire \"optparse\"\n"` gives `["optparse"]`.
  - **jruby shebang:** `exe/my_gem` with `"#!/usr/bin/env jruby\nrequire \"optparse\"\n"` gives `["optparse"]`.
  - **Non-Ruby file in `lib/`:** `lib/my_gem/template.erb` with `"<%= name %>\n"`, plus `require "json"`, gives `["json"]`.
  - **Excluded file:** `lib/my_gem/templates/migration.rb` with `"<%= name %>\nrequire \"socket\"\n"`, read with `exclude: ["lib/my_gem/templates/**/*.rb"]`, gives `["json"]` and does not raise.
  - **RubyGems-only names:** `require "net/https"` gives `["net-http"]`, and `require "optionparser"` gives `["optparse"]`. Name both tests after this: only RubyGems can name the gem. No hyphenated prefix or first segment is stdlib.
  - **Full `ParseError` message:** change the existing example to assert the whole message, `"lib/my_gem/broken.rb:2: unexpected local variable or method, expecting end-of-input"`.

- [ ] **Step 2: Run the spec and see it fail.**
  Run `bundle exec rspec spec/gempilot/stdlib_requires_spec.rb`.
  Expected: these fail:
  - the `.rake` example
  - the `ruby3.4` example
  - the `jruby` example
  - the exclude example: `unknown keyword: :exclude`

  These pass, because they pin behaviour that already works:
  - `#!/usr/bin/ruby -w`
  - the `.erb` file
  - `net/https`
  - `optionparser`
  - the full `ParseError` message

- [ ] **Step 3: Change `lib/gempilot/stdlib_requires.rb`.**
  - The glob becomes `lib/**/*.{rb,rake}`.
  - The shebang regex becomes `/\A#!.*ruby/`.
  - `sources` rejects the files that `exclude` matches.

- [ ] **Step 4: Run the spec again.**
  Run `bundle exec rspec spec/gempilot/stdlib_requires_spec.rb`. Expected: all pass.

- [ ] **Step 5: Commit.**
  The message is "Scan .rake files and any ruby shebang; let a gem exclude files from rbs:stdlib".

### Task 3: RBSTask passes `stdlib_exclude:` through and gives an accurate removal reason

**Files:**
- Modify: `lib/gempilot/rbs_task.rb`, `spec/gempilot/rbs_task_spec.rb`
- Create: `sig/gempilot/rbs_task.rbs` (only if `rbs:validate` needs it for the new ivar; otherwise skip it and note that in the ledger)

**Interfaces:**
- Consumes: `StdlibRequires.new(root, stdlib:, exclude:)` from Task 2.
- Produces: `RBSTask.new(root: Dir.pwd, stdlib_exclude: [])`. The new removal reason is `"no Ruby file in lib/ or exe/ requires it"`.

- [ ] **Step 1: Write the failing examples in `rbs_task_spec.rb`.**
  - **Exclusion through the task:** with a context-local `subject(:rbs_task) { described_class.new(root: Pathname.pwd, stdlib_exclude: ["lib/my_gem/templates/**/*.rb"]) }` and `lib/my_gem/templates/x.rb` containing `"<%= name %>\n"`, `invoke("rbs:stdlib")` does not raise and `gem_names(collection)` is `["json"]`.
  - **Removal reason:** in "when the collection already lists gems", the "says what it removed and why" output becomes `"Added socket to rbs_collection.yaml\nRemoved erb from rbs_collection.yaml: no Ruby file in lib/ or exe/ requires it\n"`.
  - **Init-written YAML:** move "adds only that one library" and "says what it added" into the "when rbs_collection.yaml is missing" context. Add "keeps every setting init wrote": run `invoke("rbs:collection:init")` and capture `YAML.load_file(collection).except("gems")`, then run `invoke("rbs:stdlib")` and expect the same value.

- [ ] **Step 2: Run the spec and see it fail.**
  Run `bundle exec rspec spec/gempilot/rbs_task_spec.rb -e "rbs:stdlib"`.
  Expected: the exclusion example fails with `unknown keyword: :stdlib_exclude` and the reason example fails. The moved examples pass.

- [ ] **Step 3: Change `lib/gempilot/rbs_task.rb`.**
  - Add the `stdlib_exclude:` keyword and keep its value.
  - Pass it as `exclude:` in `sync_stdlib`.
  - Change the reason text.

- [ ] **Step 4: Run the spec again.**
  Run `bundle exec rspec spec/gempilot/rbs_task_spec.rb`. Expected: all pass.

- [ ] **Step 5: Commit.**
  The message is "Let RBSTask exclude files from rbs:stdlib, and word removals accurately".

### Task 4: Make the docs say what the code does

**Files:**
- Modify:
  - `lib/gempilot/rbs_collection.rb` (RDoc at lines 4-9)
  - `lib/gempilot/rbs_task.rb` (RDoc at lines 6-21)
  - `lib/gempilot/rbs_stdlib.rb` (RDoc at lines 2-4)
  - `lib/gempilot/stdlib_requires.rb` (comments at lines 15 and 29-30)
  - `CLAUDE.md`
  - `docs/superpowers/specs/2026-12-08-rbs-stdlib-sync-spec.md`

- [ ] **Step 1: Rewrite the RDoc.**
  - **`RBSCollection`:**
    - "#sync_stdlib adds the given standard libraries that are missing and removes plain `name:` entries for stdlib not given or retired by rbs; other entries stay."
    - Its example shows the starting file `gems:\n  - name: erb\n` and the result `[["json"], ["erb"]]`.
  - **`RBSTask`:** "rake setup adds the stdlib the gem's `lib/` and `exe/` code requires to `rbs_collection.yaml` and removes plain stdlib entries nothing requires; entries for other gems, or with a key besides `name`, stay." Add a `stdlib_exclude:` line to the example.
  - **`RBSStdlib`:** "A library rbs retired, into a bundled gem or into core, is not among them."
  - **`StdlibRequires`:**
    - The comment for name mapping becomes "…go by rbs's name: the hyphenated path (`cgi/escape` → `cgi-escape`) or the first segment (`socket`, `digest/sha2` → `digest`)."
    - `ParseError` becomes "Raised for a source file Prism cannot parse."

- [ ] **Step 2: Update `CLAUDE.md`.**
  - Split the `RBSTask` bullet into sub-bullets: membership, mapping, the sync rules, the errors, and `stdlib_exclude:`.
  - Call `set` core, not deprecated.

- [ ] **Step 3: Update the spec doc.**
  - **Terms:** in the Terms block, rbs *logs* about retired entries. It does not always warn.
  - **Empty file:** the empty-file case raises `EMPTY`.
  - **New invalid cases:** add `MANY_DOCUMENTS` and `DUPLICATE_KEYS` to the invalid list.
  - **StdlibRequires:** it scans `lib/**/*.{rb,rake}`, the shebang regex is `/\A#!.*ruby/`, and it takes the `exclude:` option.
  - **Paths only RubyGems names:** add rows for `net/https` → `net-http` and `optionparser` → `optparse`.
  - **"existing list" case:** lib requires json, io/console and socket. Drop `json-schema-x`.
  - **Removal reason:** the new reason text.
  - **cleanup:** drop line 196.
  - **Out of scope:** add these:
    - an `exe/` script without a shebang
    - prefix over-match (`net/http/persistent` → `net-http`)
    - the write is not atomic
    - Psych alias and class errors that don't name the file

- [ ] **Step 4: Run the full verification.**
  Run `bundle exec rspec; bundle exec rake test; bundle exec rubocop; bundle exec rake rbs:validate`. Expected: 0 failures, no offenses, and validate succeeds.

- [ ] **Step 5: Commit and push.**
  The message is "Say exactly what rbs:stdlib keeps and removes". Push to `rbs-default-gems-sync`, and update the PR #32 body with `gh pr edit 32 --body-file`.
