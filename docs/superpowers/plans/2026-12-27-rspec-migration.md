# RSpec Migration Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:dispatching-parallel-agents for Tasks 1–4, which run at the same time, and superpowers:executing-plans for Tasks 5–6. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Port the repo's 103 legacy Minitest tests to RSpec, delete `test/`, and replace PR #24.

**Context:** CI only runs `rake spec`, so the tests in `test/` never run there. PR #24 did this migration in October, but it's about 160 commits behind with 18 conflicts, predates later edits to the same tests, and stubs `sh`/`system`, which `CLAUDE.md` now forbids.

**Architecture:** Four agents port separate test files in parallel, each in its own worktree so it can break `lib/` to prove its specs without disturbing the others. Their commits are cherry-picked onto `rspec-migration`, where Minitest is then removed and one fresh reviewer checks the whole branch.

**Tech Stack:** Ruby 4.0, RSpec, RuboCop (rubocop-rspec, rubocop-claude), CommandKit, Zeitwerk.

**Spec:** the Minitest suite itself, `test/` at master `96289f2`. Reference only: PR #24's specs, `git show "origin/dev/rspec-migration:<path>"`. When they disagree, `test/` wins.

**Base:** branch `rspec-migration`, worktree `/workspace/gempilot_wts/rspec-migration`, cut from `96289f2`. It has no commits yet.

## Global Constraints

- Every old test maps to a new example, or to an existing one that makes the same assertion on the same input. Each task returns that table: old test → `file:line`.
- Carry the old assertions over with their exact strings. Never weaken one.
- Fixture gems use `GemLayout` (`write_gem`, `inflect`, `write_file`). Generated files are read with `FileHelpers#read`.
- `include FileUtils` in a spec that calls it more than once.
- Never shell out directly; use `Gempilot::Shell`. Commands that must not run for real use `Shell::StubGateway` with `Shell.with_gateway`. Never stub `sh` or `system`.
- `subject(:command)` built with `stdout: StringIO.new`. Use `:aggregate_failures` when an example has several expectations. No new RuboCop disables.
- Specs matching `spec/gempilot/cli/commands/` or `spec/gempilot/cli/gem_scaffold_*` already run in a temporary directory. Others ask for one with `:tmpdir`.
- Tasks 1–4 commit only the spec files they list. They don't edit `test/`, push, or start other agents. If a port exposes a real bug in `lib/`, report it; don't fix it.
- Gems made by `gempilot create` keep their Minitest option: `data/templates/` and `lib/` don't change.
- Run everything with the isolated gems: `GEM_HOME=/tmp/claude-1000/s/614265611661/scratchpad/bundle/ruby/4.0.0`, and `GEM_PATH` set to that directory followed by the default `gem env gempath`.

## Review Focus

These behaviours exist today, but the old tests don't check them. Each gets an example in the task named.

1. `gempilot release` outside a gem runs no command at all (Task 4). The old test only checks the exit code, and a slip here could publish.
2. `gempilot destroy class WrongGem::Foo` removes `lib/my_gem/wrong_gem/foo.rb` (Task 3). The old test only checks for exit 0, which it gets even if nothing is removed.
3. `gempilot console` launches the gem's `bin/console` outside gempilot's bundle (Task 4). Only its failures are tested today.
4. `gempilot bump minor` exits 1 when the rake task fails (Task 4).
5. `gempilot new widget MyGem::Foo` writes nothing (Task 2). The old test only checks the exit code.

---

## Parallel: Tasks 1–4

**Setup, once, before dispatch:** save this plan as `docs/superpowers/plans/2026-12-27-rspec-migration.md` and commit it to `rspec-migration`. From there, create worktrees `/workspace/gempilot_wts/rspec-port-{scaffold,new,destroy,rest}` on branches of the same names, and run `bundle install` in each.

**Steps, the same for each task:**

- [ ] **Step 1:** Write the listed specs.
- [ ] **Step 2:** Run them: `bundle exec rspec <files>`. Expected: 0 failures.
- [ ] **Step 3:** Prove they can fail. Make each listed break on its own, confirm that a new spec fails, then undo it. Expected at the end: `git status --short lib data` prints nothing.
- [ ] **Step 4:** Run `bundle exec rubocop <files>`. Expected: no offenses.
- [ ] **Step 5:** Commit, and return the mapping table plus which example caught each break.

### Task 1: `gem_scaffold_test.rb` (48 tests)

**Files:**
- Create: `spec/support/scaffold_helpers.rb`
- Create: `spec/gempilot/cli/gem_scaffold_{layout,lib,tests,gemspec,gemfile,tooling}_spec.rb`
- Create: `spec/gempilot/cli/commands/create_spec.rb`

**Interfaces:**
- Produces: `ScaffoldHelpers#scaffold(gem_name, *options)`, which runs `GemScaffold` with the same default arguments as the old test's private `scaffold`. Existing `gem_scaffold_*` specs keep their own copies.

| New spec | Old tests it takes |
|---|---|
| `layout` (11) | directory structure, executable bin scripts, config files, `--exe`, RSpec directory and files, hyphenated lib structure, no `rakelib/` or `version.rake`, no leading blank lines (Minitest and RSpec) |
| `lib` (9) | entry file and version file contents: flat, multi-word, hyphenated, the shim, frozen `VERSION` |
| `tests` (8) | `test_helper`, `spec_helper`, gem test or spec, Zeitwerk test or spec, hyphenated module names |
| `gemspec` (5) | metadata, `git ls-files`, glob fallback, hyphenated require path and module |
| `gemfile` (4) | gempilot and rspec entries, alphabetical order (Minitest and RSpec) |
| `tooling` (10) | `.rubocop.yml`, `Rakefile`, `ci.yml` |
| `commands/create_spec` (1) | author default without any git config; keep the child process, run through `Shell.capture` |

Drop `test_rakefile_wires_gempilot_zeitwerk_task`: `gem_scaffold_rakefile_spec.rb:22-32` already makes all three assertions on the same gem.

**Breaks:** remove the `Dir.glob` fallback from the gemspec template; remove `.freeze` from the version template; swap two gems in the Gemfile template.

### Task 2: `new_command_test.rb` (19 tests)

**Files:**
- Create: `spec/gempilot/cli/commands/new_spec.rb`

Group by `class`, `module`, `command` and errors, with contexts for Minitest gems and RSpec gems (`spec/spec_helper.rb` present, no `test/`). Keep the `WrongGem::Foo` case: `new_namespace_spec.rb` only covers `Services::Auth`.

Add, for Review Focus 5:

```ruby
it "writes nothing for an unknown type" do
  expect { command.main(["widget", "MyGem::Foo"]) }.not_to(change { Dir.glob("**/*") })
end
```

**Breaks:** make `new` skip the test file; make `new module` write a test file; leave the gem module out of the generated class.

### Task 3: `destroy_command_test.rb` (14 tests)

**Files:**
- Create: `spec/gempilot/cli/commands/destroy_spec.rb`

Create every file before destroying it, so that "doesn't exist" proves it was removed.

Add, for Review Focus 2:

```ruby
it "removes a constant from another root under the gem's module" do
  write_file("lib/my_gem/wrong_gem/foo.rb")
  command.main(["class", "WrongGem::Foo"])
  expect(File).not_to exist("lib/my_gem/wrong_gem/foo.rb")
end
```

**Breaks:** stop removing empty parent directories; remove parent directories that aren't empty; skip the test file.

### Task 4: the five small files (22 tests)

**Files:**
- Create: `spec/gempilot/cli/commands/{bump,console,release}_spec.rb`, `spec/gempilot/cli/generator_spec.rb`
- Modify: `spec/gempilot_spec.rb`: add `ROOT` is a `Pathname`

Drop `test_that_it_has_a_version_number`, which `gempilot_spec.rb` already covers. `generator_spec.rb` uses `:tmpdir` and builds its class with `stub_const("TestGenerator", Class.new(Gempilot::CLI::Command))`, because the command needs a name. Its three `run_command` tests keep running real, harmless commands.

Add, for Review Focus 1, 3 and 4, with `stubs` a `StubGateway`:

```ruby
# release_spec, with the gemspec removed
Gempilot::Shell.with_gateway(stubs) { command.main([]) }
expect(stubs.invocations).to be_empty

# console_spec, with bin/console present and stubbed by its full path
expect(stubs.invocations.last).to have_attributes(command: [console_path], unbundled: true)

# bump_spec, with "version:bump[minor]" stubbed to exit 1
expect(exit_code).to eq(1)
```

**Breaks:** make `release` ignore `CommandFailed`; make `bump` accept any segment; make `run_command` skip printing.

---

## Task 5: Remove Minitest from the repo

**Files:**
- Delete: `test/`
- Modify: `Gemfile`, `Rakefile`, `.rubocop.yml`, `rbs_collection.lock.yaml`, `CLAUDE.md`, `README.md`

- [ ] **Step 1:** Cherry-pick the four commits onto `rspec-migration`. Check the four tables together account for all 103 tests, and open the cited spec for every "already covered" claim.
- [ ] **Step 2:** Run `bundle exec rake test` and the full RSpec suite while both exist. Expected: 103 runs and 0 failures; RSpec 0 failures.
- [ ] **Step 3:** Delete `test/`, then:
  - `Gemfile`: drop `minitest`, `minitest-reporters`, `rubocop-minitest`
  - `Rakefile`: drop the Minitest task, the two `test/` RuboCop patterns, and `:test` from `default`
  - `.rubocop.yml`: drop the `rubocop-minitest` plugin, `Minitest/MultipleAssertions`, and every `test/**/*` exclude
- [ ] **Step 4:** Update the docs:
  - `CLAUDE.md`, Testing: the repo's tests are RSpec under `spec/`, run with `bundle exec rspec`; generated gems still offer Minitest or RSpec
  - `README.md` line 148: `` `rake` runs the RSpec suite, RuboCop, and RBS validation. ``
- [ ] **Step 5:** Run `bundle install`, then `bundle exec rake rbs:collection:update`.
- [ ] **Step 6:** Verify with the full RSpec suite in parallel groups, `rake rubocop` and `rake rbs:validate`. Expected: all pass, including `spec/e2e/create_spec.rb` and `new_spec.rb`, which build and test real Minitest gems.
- [ ] **Step 7:** Commit.

## Task 6: Review and pull request

- [ ] **Step 1:** Give one fresh reviewer the branch diff, the old `test/` at `96289f2` and the mapping table, but not our conclusions. Ask for lost or weakened assertions and `CLAUDE.md` violations. Fix what holds up, then repeat Task 5 Step 6.
- [ ] **Step 2:** Push `rspec-migration` and open a PR to master with the mapping table in its description.
- [ ] **Step 3:** Wait for CI. Expected: green, with the same example count as the local run.
- [ ] **Step 4:** Close #24 with a comment linking to the new PR. Leave merging to the owner.
- [ ] **Step 5:** Remove the four `rspec-port-*` worktrees and their local branches.

## Not included

- The `rbs:collection:update` step in generated gems' CI template: a separate small PR, still waiting for the owner's go-ahead.
- The 0.5.0 release, PRs #19 and #21, and the three older worktrees.
