# require_relative Review Fixes Implementation Plan

> **Updated (2026-12-08, PR #31):** `New#command_test_path` no longer exists; a command's paths come from `GemContext#command_constant` (`GemConstant#lib_path` / `#test_path`).
>
> **Superseded in part (2026-12-08):** generated files now load the entry point with `require_relative` as well. Zeitwerk 2.8.3 takes the loader root from the caller path, and on Ruby 4.0 both `require` and `require_relative` report the real path, so the README caveat does not apply.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix every issue the PR #30 review found: make generated files load the gem's entry point with `require` again (Zeitwerk requires it), keep `require_relative` for everything else the gem generates, and add tests that actually run the generated files.

**Architecture:** A generated file loads one of two kinds of target. The **entry point** (`lib/<gem>.rb`, or `lib/<require_path>.rb` for a hyphenated gem) must be loaded with `Kernel#require`, because Zeitwerk's `for_gem` and `for_gem_extension` work out the loader's root from how that file was loaded. **Helpers and non-entry lib files** (`test_helper`, `spec_helper`, `lib/<require_path>/cli`) use `require_relative`, with the path worked out from the generated file's own location. The e2e specs then run real generated gems so that a wrong path fails with a `LoadError` rather than passing a string assertion.

**Tech Stack:** Ruby 4.0, Zeitwerk 2.8 (`Loader.for_gem`, `Loader.for_gem_extension`), ERB templates, `Pathname#relative_path_from`, Minitest (`test/`), RSpec 3 (`spec/`, including `spec/e2e/`).

**Spec:** PR #30 review findings (no design doc). The authority for the entry-point rule is the Zeitwerk 2.8.3 README, lines 448 and 525: *"the entry point of the gem has to be loaded with `Kernel#require` … Loading that file with `Kernel#load` or `Kernel#require_relative` won't generally work."* Line 495 shows the hyphenated shim with the comment *"For technical reasons, this cannot be require_relative."*

## Global Constraints

- Entry-point loads use `require "<%= @require_path %>"`. This applies to `test/test_helper.rb.erb`, `spec/spec_helper.rb.erb`, `bin/console.erb`, `exe/gem_name.erb` and the hyphenated branch of `lib/gem_name.rb.erb`.
- Every other require of a file inside the generated gem uses `require_relative`, with a path relative to the generated file. Files Zeitwerk manages (everything under `lib/<require_path>/`) are never required from generated tests; Zeitwerk autoloads them.
- Requires of other gems (`zeitwerk`, `minitest/autorun`, `bundler/setup`, `irb`, `stringio`, `gempilot/*_task`) stay `require`.
- The `--require spec_helper` line in `data/templates/gem/rspec.erb` is an RSpec option. Leave it alone.
- Repo style: double-quoted strings, no `# frozen_string_literal:` comments, method bodies of 10 lines at most (`bundle exec rubocop` must stay clean).
- CLAUDE.md: specs in `spec/e2e/` use no mocks or stubs and never patch generated files. If a real run fails, fix gempilot's code or templates.
- Commit messages are plain imperative sentences, with no conventional-commit prefix. End each one with `Claude-Session: https://claude.ai/code/session_01NVL7F8qtqLFKtHbj3c5Ske`.
- Baseline on branch `require-relatives`: `bundle exec rake test` gives 104 runs and 0 failures. `bundle exec rspec` gives 304 examples with 1 failure, in `spec/gempilot/rbs_task_spec.rb:88`. That failure is flaky (it fetches an RBS collection over the network) and passes on its own.

## Review Focus

1. **Hyphenated gem, `gempilot new class`:** for `gempilot-encryption`, the test for `Gempilot::Encryption::Services::Auth` lives one directory deeper (`test/gempilot/encryption/services/auth_test.rb`) and must get `require_relative "../../../test_helper"`. Unit test in Task 2, real run in Task 4.
2. **Running a generated test file directly**, as `bundle exec ruby test/<path>_test.rb` without `-Itest`, must work. This is the only check that tells `require_relative "…/test_helper"` apart from a bare `require "test_helper"`. Covered in Task 4.
3. **A newly scaffolded rspec gem** must pass its own `bundle exec rake`. Today nothing runs the rspec templates. Covered in Task 3.
4. **A newly scaffolded `--exe` gem's executable** must run and exit 0. Today nothing runs `exe/`. Covered in Task 3.
5. **The rspec spec that `gempilot new` generates** must load through `bundle exec rspec <file>`. Covered in Task 4.

## Out of Scope (owned by another plan)

The review also found three problems with `gempilot new command` that existed before this PR:
- the generated test requires `lib/<gem>/cli`, which a new gem doesn't have
- `command.rb.erb` requires `../command`, which also doesn't exist
- generated gems don't inflect `cli` to `CLI`

All three are covered by `docs/superpowers/plans/2026-09-23-command-generation-bootstrap.md` (issue `69816386-9F7F-11F1-8629-FE6CB9572C2F`, still open). Task 2 updates that plan so that running it later won't undo this work.

---

### Task 1: Load the entry point with `require`

**Files:**
- Modify: `data/templates/gem/test/test_helper.rb.erb:10`
- Modify: `data/templates/gem/spec/spec_helper.rb.erb:1`
- Modify: `data/templates/gem/bin/console.erb:4`
- Modify: `data/templates/gem/exe/gem_name.erb:3`
- Modify: `data/templates/gem/lib/gem_name.rb.erb:2`
- Test: `test/gempilot/cli/gem_scaffold_test.rb`

**Interfaces:**
- Consumes: nothing new.
- Produces: generated entry-point loads read `require "<require_path>"`. Task 3's e2e specs depend on these files loading for real.

- [ ] **Step 1: Write the failing tests.** In `gem_scaffold_test.rb`, change these assertions back to `require` and add a `refute` so `require_relative` can't return without notice:

```ruby
# test_creates_test_helper
assert_includes test_helper, 'require "test_gem"'
refute_includes test_helper, "require_relative"

# test_rspec_spec_helper_content
assert_includes helper, 'require "test_gem"'
refute_includes helper, "require_relative"

# test_hyphenated_gem_shim_requires_real_path
assert_includes shim, 'require "gempilot/encryption"'
refute_includes shim, "require_relative"

# test_hyphenated_gem_templates_use_slash_require_path (test_helper part)
assert_includes helper, 'require "gempilot/encryption"'

# test_hyphenated_gem_console_uses_slash_require
assert_includes console, 'require "gempilot/encryption"'

# test_exe_flag_creates_executable
assert_includes File.read("test_gem/exe/test_gem"), 'require "test_gem"'
```

Also add a non-hyphenated console test, since only the hyphenated console is checked today:

```ruby
def test_console_requires_the_entry_point
  scaffold("test_gem")

  assert_includes File.read("test_gem/bin/console"), 'require "test_gem"'
end
```

- [ ] **Step 2: Run the tests and confirm they fail.**
Run: `bundle exec ruby -Itest -Ilib test/gempilot/cli/gem_scaffold_test.rb`
Expected: 7 failures. Each says the file contains `require_relative "../lib/…"` (or `require_relative "gempilot/encryption"` for the shim).

- [ ] **Step 3: Change the five templates back** to `require "<%= @require_path %>"`. This undoes the matching lines of commit `HEAD` on this branch. Leave `require_relative "test_helper"` in `test/gem_name_test.rb.erb` and `test/zeitwerk_test.rb.erb` as it is.

- [ ] **Step 4: Run the tests and confirm they pass.**
Run: `bundle exec rake test`
Expected: `105 runs, … 0 failures, 0 errors`

- [ ] **Step 5: Commit.**

```bash
git add data/templates/gem test/gempilot/cli/gem_scaffold_test.rb
git commit -m "Load generated gems' entry point with require

Zeitwerk documents that a gem's entry point must be loaded with
Kernel#require; for_gem and for_gem_extension derive the loader from it.

Claude-Session: https://claude.ai/code/session_01NVL7F8qtqLFKtHbj3c5Ske"
```

---

### Task 2: Relative helper requires — rename, hyphenated coverage, scaffolded specs

**Files:**
- Modify: `lib/gempilot/cli/commands/new.rb` (rename `relative_require` and update its 5 call sites)
- Modify: `data/templates/gem/spec/gem_name_spec.rb.erb`, `data/templates/gem/spec/zeitwerk_spec.rb.erb` (add a first line)
- Modify: `docs/superpowers/plans/2026-09-23-command-generation-bootstrap.md` (the `rspec_command_content` / `minitest_command_content` snippets near lines 546 and 558)
- Test: `test/gempilot/cli/new_command_test.rb`, `test/gempilot/cli/gem_scaffold_test.rb`

**Interfaces:**
- Consumes: `GemConstant#test_path(framework)` and `New#command_test_path(file_name)`, both of which return paths relative to the gem root. The method below relies on the working directory being the gem root, which `GemContext#detect_gem_context` ensures by exiting when there's no `*.gemspec` in the cwd.
- Produces: `New#relative_path_to(from_file, target) -> String` (private), which replaces `relative_require`. Both arguments are paths relative to the gem root, and the result is `target` relative to `File.dirname(from_file)`. For example, `relative_path_to("test/my_gem/a_test.rb", "test/test_helper")` returns `"../test_helper"`.

- [ ] **Step 1: Write the failing tests.** In `new_command_test.rb`, add a helper and three tests for a hyphenated gem. The gem name comes from the gemspec filename, so the helper swaps out the fixture's gemspec:

```ruby
def use_hyphenated_gem
  rm("my_gem.gemspec")
  File.write("my-gem.gemspec", 'Gem::Specification.new { |s| s.name = "my-gem" }')
end

def test_new_class_in_hyphenated_gem_requires_test_helper_relatively
  use_hyphenated_gem
  run_new_command("class", "My::Gem::Services::Auth")

  assert_includes File.read("test/my/gem/services/auth_test.rb"),
                  'require_relative "../../../test_helper"'
end

def test_new_class_in_hyphenated_rspec_gem_requires_spec_helper_relatively
  use_hyphenated_gem
  rm_rf("test")
  mkdir_p("spec")
  File.write("spec/spec_helper.rb", "")
  run_new_command("class", "My::Gem::Services::Auth")

  assert_includes File.read("spec/my/gem/services/auth_spec.rb"),
                  'require_relative "../../../spec_helper"'
end

def test_new_command_in_hyphenated_gem_requires_relatively
  use_hyphenated_gem
  mkdir_p("lib/my/gem/cli/commands")
  run_new_command("command", "deploy")
  content = File.read("test/my/gem/cli/commands/deploy_test.rb")

  assert_includes content, 'require_relative "../../../../test_helper"'
  assert_includes content, 'require_relative "../../../../../lib/my/gem/cli"'
end
```

In `gem_scaffold_test.rb`, add:

```ruby
def test_rspec_specs_require_spec_helper_relatively
  scaffold("test_gem", "--test", "rspec")

  assert_includes File.read("test_gem/spec/test_gem_spec.rb"), 'require_relative "spec_helper"'
  assert_includes File.read("test_gem/spec/zeitwerk_spec.rb"), 'require_relative "spec_helper"'
end

def test_zeitwerk_test_requires_test_helper_relatively
  scaffold("test_gem")

  assert_includes File.read("test_gem/test/zeitwerk_test.rb"), 'require_relative "test_helper"'
end
```

- [ ] **Step 2: Run the tests and see which fail.**
Run: `bundle exec rake test`
Expected: only `test_rspec_specs_require_spec_helper_relatively` fails. The three hyphenated `new` tests and the zeitwerk test should already pass, since they pin behaviour that already works. If any of them fails, stop: the depth calculation has a bug, so fix that before going on.

- [ ] **Step 3: Implement the changes.**
  - Add `require_relative "spec_helper"` followed by a blank line at the top of `spec/gem_name_spec.rb.erb` and `spec/zeitwerk_spec.rb.erb`. The scaffolded specs then match the ones `gempilot new` generates. `.rspec`'s `--require spec_helper` loads the same real path, so it doesn't load twice.
  - In `new.rb`, rename `relative_require` to `relative_path_to` and update all 5 call sites. The body stays the same.
  - In the command-bootstrap plan, replace `require "spec_helper"` / `require "test_helper"` in its `rspec_command_content` / `minitest_command_content` snippets with the `require_relative "#{relative_path_to(test_path, …)}"` forms now in `new.rb`, and keep the `(command_name, test_path)` signatures. Also add a line under that plan's Global Constraints: *"Generated requires of gem-local helpers use `require_relative` via `New#relative_path_to`; entry-point loads (`exe`, `cli.rb.erb`'s `require "<%= @require_path %>"`) stay `require` (see 2026-12-08-require-relative-review-fixes.md)."*

- [ ] **Step 4: Run the tests and lint.**
Run: `bundle exec rake test && bundle exec rubocop lib test`
Expected: `110 runs, … 0 failures, 0 errors` and `no offenses detected`.

- [ ] **Step 5: Commit.**

```bash
git add lib data test docs/superpowers/plans
git commit -m "Cover relative helper requires for hyphenated gems and scaffolded specs

Claude-Session: https://claude.ai/code/session_01NVL7F8qtqLFKtHbj3c5Ske"
```

---

### Task 3: E2E — scaffolded rspec and `--exe` gems run

**Files:**
- Modify: `spec/e2e/create_spec.rb` (two new contexts)

**Interfaces:**
- Consumes: `E2EHelpers#create(name, *options)` and `#run(*command, chdir:)`. `create` passes `--test minitest --no-exe` before `*options`, and the last flag wins, so `create("x", "--test", "rspec")` and `create("x", "--exe")` override those defaults.
- Produces: nothing used by later tasks.

- [ ] **Step 1: Write the specs.**

```ruby
context "with --test rspec" do
  before { create("rspec_gem", "--test", "rspec") }

  it "passes its own default rake task" do
    expect(run("bundle", "exec", "rake", chdir: "rspec_gem")).to be_success
  end
end

context "with a hyphenated gem name and --test rspec" do
  before { create("gempilot-rspecenc", "--test", "rspec") }

  it "passes its own default rake task" do
    expect(run("bundle", "exec", "rake", chdir: "gempilot-rspecenc")).to be_success
  end
end

context "with --exe" do
  before { create("exe_gem", "--exe") }

  it "runs its executable" do
    expect(run("bundle", "exec", "exe/exe_gem", chdir: "exe_gem")).to be_success
  end
end
```

- [ ] **Step 2: Run them.**
Run: `bundle exec rspec spec/e2e/create_spec.rb -e "rspec" -e "--exe"`
Expected: 3 examples, 0 failures. Each one creates a real gem and needs network access, so it takes a few minutes.

- [ ] **Step 3: If one fails, fix gempilot.** Read the captured output (`run(...).output`) to find the cause, then fix the template or the code. Never patch the generated gem and never relax the expectation (see CLAUDE.md). One possible lead: during the review, a generated rspec gem raised `NoMethodError` at `config.disable_monkey_patching!` when run outside `bundle exec`. If that also happens under `bundle exec rake`, it's a real template bug and gets fixed here. Rerun Step 2 until it passes.

- [ ] **Step 4: Commit.**

```bash
git add spec/e2e/create_spec.rb data lib
git commit -m "Run scaffolded rspec and --exe gems end to end

Claude-Session: https://claude.ai/code/session_01NVL7F8qtqLFKtHbj3c5Ske"
```

---

### Task 4: E2E — files from `gempilot new class` load in a real gem

**Files:**
- Create: `spec/e2e/new_spec.rb`

**Interfaces:**
- Consumes: `E2EHelpers` (`create`, `run`), Task 1's `require` entry points, Task 2's relative helper requires.
- Produces: nothing.

- [ ] **Step 1: Write the spec.** Use `require "spec_helper"`, tag it `:integration` and `include E2EHelpers`, like `create_spec.rb`. Don't use `new command` here: it can't produce a runnable gem until the command-bootstrap plan has landed.

```ruby
RSpec.describe "gempilot new class", :integration do
  include E2EHelpers

  context "in a minitest gem" do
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

  context "in a hyphenated minitest gem" do
    before do
      create("gempilot-encryption")
      run("gempilot", "new", "class", "Gempilot::Encryption::Services::Auth", chdir: "gempilot-encryption")
    end

    it "generates a test that runs on its own" do
      expect(run("bundle", "exec", "ruby", "test/gempilot/encryption/services/auth_test.rb",
                 chdir: "gempilot-encryption")).to be_success
    end
  end

  context "in an rspec gem" do
    before do
      create("rspec_gem", "--test", "rspec")
      run("gempilot", "new", "class", "RspecGem::Services::Auth", chdir: "rspec_gem")
    end

    it "generates a spec that loads" do
      expect(run("bundle", "exec", "rspec", "spec/rspec_gem/services/auth_spec.rb", chdir: "rspec_gem")).to be_success
    end
  end
end
```

Each `before` runs once per example. If the repo's `Metrics/BlockLength` or `RSpec/MultipleMemoizedHelpers` cops object, split contexts into separate `describe` blocks instead of disabling the cop.

- [ ] **Step 2: Run it.**
Run: `bundle exec rspec spec/e2e/new_spec.rb`
Expected: 4 examples, 0 failures. Running the file directly with `ruby` passes only if `require_relative "…/test_helper"` resolves and `test_helper`'s `require "<gem>"` finds `lib` through Bundler.

- [ ] **Step 3: If one fails, fix gempilot** under the same rule as Task 3 Step 3. For example, if the generated `assert true` placeholder fails something under `rake test`, change `minitest_class_content` in `new.rb` and its unit test, not the spec.

- [ ] **Step 4: Run the full gate.**
Run: `bundle exec rake test && bundle exec rubocop && bundle exec rspec`
Expected: minitest shows 0 failures; RuboCop reports no offenses; RSpec shows 0 failures, apart from the known flaky `spec/gempilot/rbs_task_spec.rb:88`. If that one fails, rerun it on its own to confirm.

- [ ] **Step 5: Commit, push and update the PR.**

```bash
git add spec/e2e/new_spec.rb data lib test
git commit -m "Run gempilot new class output in real gems

Claude-Session: https://claude.ai/code/session_01NVL7F8qtqLFKtHbj3c5Ske"
git push
```

Then edit PR #30's description (`gh pr edit 30 --body …`). It should say:
- entry-point loads stay `require`, citing the Zeitwerk README
- only helper requires and non-entry lib requires became `require_relative`
- the new e2e coverage
- the existing `new command` problems are left to the command-bootstrap plan

End the description with `https://claude.ai/code/session_01NVL7F8qtqLFKtHbj3c5Ske`.
