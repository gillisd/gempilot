# Gem File Allowlist Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ship only runtime files in the gempilot gem and in every gem `gempilot create` generates, instead of every tracked file minus a short denylist.

**Architecture:** Both gemspecs (`gempilot.gemspec` and `data/templates/gem/gemspec.erb`) keep their shape (`git ls-files` through `IO.popen`, then a `Dir.glob` fallback when that comes back empty) but pass an allowlist as a pathspec, `git ls-files -z -- <paths>`, instead of rejecting prefixes. The fallback globs the same allowlist and keeps files only. Specs load each gemspec in a child Ruby process and assert on `spec.files`.

**Tech Stack:** Ruby 4.0, RubyGems `Gem::Specification`, git, RSpec.

**Spec:** No separate spec doc. This plan follows the hygiene audit of the published `gempilot-0.5.0.gem` (2027-01-01). It shipped 26 files that should not be there: `.claude/memory/*`, `.claude/skills/using-command-kit/*`, `CLAUDE.md`, `docs/superpowers/**` (13 files, ~300 KB), `issues.rec` (it contains a local home-directory path), `.rspec`, `.rubocop.yml`, `.ruby-version`, `rbs_collection.yaml`, `rbs_collection.lock.yaml` and `Rakefile`.

## Global Constraints

- gempilot's allowlist: `lib exe sig data README.md LICENSE.txt`. `data/templates` is read at runtime through `Gempilot::ROOT`. Gems that use gempilot load `sig/` through `rbs collection`.
- The generated gem's allowlist: `lib exe sig README.md LICENSE.txt`. Keep `sig` even though the scaffold writes none: the gem's author may add one later.
- Drop `Rakefile` from both fallbacks.
- Keep `IO.popen`, `ls-files`, `Dir.glob` and `files.empty?` in the template. The legacy Minitest tests `test_gemspec_uses_git_ls_files` and `test_gemspec_has_glob_fallback` assert them, and CLAUDE.md documents the generated gem as "`git ls-files`-based gemspec with glob fallback for non-git repos".
- Both gemspecs run an identical file-selection expression except for the allowlist.
- New tests go in RSpec only (CLAUDE.md). Load a gemspec in a child process through `Gempilot::Shell.capture`, never `system` or backticks, so `require_relative ".../version"` doesn't define constants in the spec process.

## Review Focus

1. **A gem inside a larger git repo (a monorepo subdirectory):** `spec.files` lists paths relative to the gem's directory and nothing from sibling directories. Test in Task 2.
2. **No git repo (a `--no-git` scaffold, or a tarball):** the fallback returns only allowlisted files and no directory entries (`Dir.glob("lib/**/*")` also yields `lib/test_gem`). Test in Task 1 (gempilot) and Task 2 (template).
3. **An untracked file under `lib/` in a git repo:** it is not shipped. The existing behavior of using tracked files only has to survive the allowlist. Test in Task 2.
4. **A gem generated with `--no-exe`:** `spec.executables` is `[]` and loading doesn't fail. Test in Task 2.
5. **The installed gem still finds its templates:** `gempilot create` and `gempilot new` still work from an installed build. The e2e suite (`spec/e2e/`) already covers this because it builds and installs the gem. Task 1 runs it.

---

### Task 1: Allowlist gempilot's own gemspec

**Files:**
- Create: `spec/support/gemspec_files.rb`
- Create: `spec/gemspec_spec.rb`
- Modify: `gempilot.gemspec`

**Interfaces:**
- Produces: `GemspecFiles#gemspec_files(gemspec) -> Array[String]`, a spec helper module. It runs `RbConfig.ruby -e 'puts Gem::Specification.load(ARGV[0]).files' <gemspec>` through `Gempilot::Shell.capture(..., chdir: File.dirname(gemspec), unbundled: true)`, raises with the output when the load fails, and returns the output lines sorted. Also `gemspec_executables(gemspec) -> Array[String]`, the same for `.executables`. Give the module an RDoc header with a usage example, like the other `spec/support` files.

- [ ] **Step 1: Write the failing spec `spec/gemspec_spec.rb`**

```ruby
RSpec.describe "gempilot.gemspec" do
  include GemspecFiles

  let(:allowed) { %r{\A(?:(?:lib|exe|sig|data)/|README\.md\z|LICENSE\.txt\z)} }

  context "in this git checkout" do
    let(:files) { gemspec_files(InstalledGempilot::ROOT.join("gempilot.gemspec").to_s) }

    it "ships only runtime files" do
      expect(files.grep_v(allowed)).to eq([])
    end

    it "ships the executable, the templates and the signatures" do
      expect(files).to include("exe/gempilot", "data/templates/new/command.rb.erb",
                               "data/templates/gem/gemspec.erb", "sig/manifest.yaml", "lib/gempilot.rb")
    end

    it "leaves out development files" do
      expect(files).not_to include("CLAUDE.md", "issues.rec", "Rakefile", "rbs_collection.yaml", ".rubocop.yml")
    end
  end

  context "outside a git repository" do
    # Copy gempilot.gemspec and lib/gempilot/version.rb into a Dir.mktmpdir that is not inside a git repo,
    # then write: lib/gempilot.rb, exe/gempilot, sig/manifest.yaml, data/templates/new/.keep,
    # data/templates/new/command.rb.erb, README.md, LICENSE.txt, Rakefile, CLAUDE.md, docs/plan.md, .claude/memory/x.md
    it "globs only the allowlisted files" do
      expect(files).to eq(%w[LICENSE.txt README.md data/templates/new/command.rb.erb exe/gempilot
                             lib/gempilot.rb lib/gempilot/version.rb sig/manifest.yaml])
    end
  end
end
```

Leaving out `data/templates/new/.keep` is deliberate: `Dir.glob` skips dotfiles, and the directory already ships because `command.rb.erb` is in it.

- [ ] **Step 2: Run it to verify it fails**

Run: `bundle exec rspec spec/gemspec_spec.rb`
Expected: "ships only runtime files" fails and lists `.claude/...`, `CLAUDE.md`, `docs/...`, `issues.rec` and the rest. "globs only the allowlisted files" fails on `Rakefile` and the directory entries.

- [ ] **Step 3: Change the `files` selection in `gempilot.gemspec`**

Replace the `gemspec_file`, `reject` and `Dir.glob` lines with:

```ruby
  runtime_paths = %w[lib exe sig data README.md LICENSE.txt]
  files = IO.popen(["git", "ls-files", "-z", "--", *runtime_paths], chdir: __dir__, err: IO::NULL) { |ls|
    ls.readlines("\x0", chomp: true)
  }
  files = Dir.glob("{lib,exe,sig,data}/**/*", base: __dir__).select { |f| File.file?(File.join(__dir__, f)) }.push("README.md", "LICENSE.txt") if files.empty?
```

Split the fallback line if RuboCop flags its length. `base: __dir__` makes the fallback work when the gemspec is loaded from another directory.

- [ ] **Step 4: Run the spec, the e2e suite and RuboCop**

Run: `bundle exec rspec spec/gemspec_spec.rb spec/e2e && bundle exec rubocop gempilot.gemspec spec/gemspec_spec.rb spec/support/gemspec_files.rb`
Expected: 0 failures, no offenses. The e2e suite needs network access.

- [ ] **Step 5: Check the built package**

Run, with `$OUT` a scratchpad directory: `gem build gempilot.gemspec --output $OUT/gp.gem && tar -xOf $OUT/gp.gem data.tar.gz | tar tz | grep -vE '^(lib|exe|sig|data)/'`
Expected: exactly `LICENSE.txt` and `README.md`.

- [ ] **Step 6: Commit**

```bash
git add gempilot.gemspec spec/gemspec_spec.rb spec/support/gemspec_files.rb
git commit -m "Ship only lib, exe, sig, data, README and LICENSE in the gempilot gem"
```

### Task 2: Allowlist the generated gem's gemspec

**Files:**
- Modify: `data/templates/gem/gemspec.erb`
- Modify: `README.md` (line 115, the "Gemspec" feature bullet)
- Create: `spec/gempilot/cli/gem_scaffold_gemspec_spec.rb`

**Interfaces:**
- Consumes: `GemspecFiles#gemspec_files` and `#gemspec_executables` from Task 1.

- [ ] **Step 1: Write the failing spec**

Follow `spec/gempilot/cli/gem_scaffold_rakefile_spec.rb`: scaffold `test_gem` with `Gempilot::CLI::GemScaffold` using `--no-git --no-exe`, inside a `Dir.mktmpdir`. Then add `CLAUDE.md`, `docs/plan.md`, `.claude/memory/x.md` and `issues.rec` in `test_gem/`. Run git with `Gempilot::Shell.run("git", ..., chdir:)`.

```ruby
context "in a git repository" do
  # git init -q test_gem; git add --all in test_gem; then write test_gem/lib/test_gem/untracked.rb
  it "ships only tracked runtime files" do
    expect(files).to eq(%w[LICENSE.txt README.md lib/test_gem.rb lib/test_gem/version.rb])
  end

  it "declares no executables without exe/" do
    expect(gemspec_executables("test_gem/test_gem.gemspec")).to eq([])
  end
end

context "inside a larger git repository" do
  # git init -q in the tmpdir itself (the parent of test_gem), add a sibling other/lib/other.rb, git add --all
  it "lists paths relative to the gem" do
    expect(files).to eq(%w[LICENSE.txt README.md lib/test_gem.rb lib/test_gem/version.rb])
  end
end

context "outside a git repository" do
  it "globs only the allowlisted files" do
    expect(files).to eq(%w[LICENSE.txt README.md lib/test_gem.rb lib/test_gem/version.rb])
  end
end
```

The expected list is exactly what the scaffold writes under `lib/` with `--no-exe` (checked 2027-01-01).

- [ ] **Step 2: Run it to verify it fails**

Run: `bundle exec rspec spec/gempilot/cli/gem_scaffold_gemspec_spec.rb`
Expected: the git contexts fail and list `CLAUDE.md`, `docs/plan.md`, `.claude/memory/x.md`, `issues.rec`, `Rakefile`, `.rubocop.yml` and the rest. The fallback context fails on `Rakefile` and the directory entries.

- [ ] **Step 3: Change the `files` selection in `data/templates/gem/gemspec.erb`**

Use Task 1's expression with `runtime_paths = %w[lib exe sig README.md LICENSE.txt]` and the fallback glob `"{lib,exe,sig}/**/*"`. Keep every other line of the template.

- [ ] **Step 4: Update README.md line 115**

New text: `- **Gemspec** that ships only \`lib/\`, \`exe/\`, \`sig/\`, README and LICENSE (from \`git ls-files\`, with a glob fallback), MFA required for RubyGems`

- [ ] **Step 5: Run the new spec, the legacy scaffold test, e2e create and RuboCop**

Run: `bundle exec rspec spec/gempilot/cli/gem_scaffold_gemspec_spec.rb spec/e2e/create_spec.rb && bundle exec rake test TEST=test/gempilot/cli/gem_scaffold_test.rb && bundle exec rubocop spec/gempilot/cli/gem_scaffold_gemspec_spec.rb`
Expected: 0 failures, including `test_gemspec_uses_git_ls_files` and `test_gemspec_has_glob_fallback`. No offenses. The generated gems' own `rake` runs inside e2e, which checks the template against their RuboCop config.

- [ ] **Step 6: Commit**

```bash
git add data/templates/gem/gemspec.erb README.md spec/gempilot/cli/gem_scaffold_gemspec_spec.rb
git commit -m "Ship only lib, exe, sig, README and LICENSE in generated gems"
```

### Task 3: Release 0.5.1 (human gate)

Publishing can't be undone. Don't start this task without the user's explicit go-ahead in this session.

- [ ] **Step 1: Run the full default task**

Run: `bundle exec rake` (with `bundle exec`: a user-installed rspec-core 4.0.0.beta1 breaks plain `rake`)
Expected: Minitest, RSpec, RuboCop and `rbs:validate` all pass.

- [ ] **Step 2: Bump and commit**

Run: `gempilot bump` (patch is the default), then commit `lib/gempilot/version.rb`.
Expected: `VERSION = "0.5.1"`.

- [ ] **Step 3: Release**

Run: `bundle exec rake release`

- [ ] **Step 4: Verify the published gem**

Run: `gem fetch gempilot -v 0.5.1` into a new scratchpad directory, then list `data.tar.gz` as in Task 1 Step 5.
Expected: no paths outside `lib/ exe/ sig/ data/ README.md LICENSE.txt`.

- [ ] **Step 5: Report to the user**

Tell the user that 0.5.0 still contains `issues.rec` with a local path, and that only they can decide to remove it with `gem yank gempilot -v 0.5.0`. Never run the yank yourself.
