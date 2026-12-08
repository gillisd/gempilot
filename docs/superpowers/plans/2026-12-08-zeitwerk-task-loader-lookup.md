# Zeitwerk Task Loader Lookup Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make `zeitwerk:validate` and `zeitwerk:all` find the gem's loaders by root directory, so they work for any `root:` and any loader layout, and make the specs fail when the lookup is wrong.

**Architecture:** The child script stops interpolating values into Ruby source. It becomes a constant, and the task passes the gem's `lib` directory and require path as arguments. The child selects every `Zeitwerk::Loader` that has a root directory at or below `lib`, comparing real paths on both sides.

**Tech Stack:** Ruby, Rake, Zeitwerk 2.8.3, RSpec, `Gempilot::Shell`.

**Spec:** There is no spec document. This plan implements the review findings on PR #31 (https://github.com/gillisd/gempilot/pull/31), restated under "Findings" below.

## Findings this plan closes

1. The lookup compares the entry file as an exact string, so `root: "."` or a root through a symlink aborts. Both work on `master`.
2. The absolute path is interpolated into single-quoted Ruby, so a path containing `'` is a syntax error.
3. A gem using `Zeitwerk::Loader.new` with `push_dir("lib/my_gem", namespace: MyGem)` doesn't manage its entry file, so the lookup aborts. `master` handled it through `MyGem::LOADER`.
4. A gem that never loads Zeitwerk dies with `uninitialized constant Zeitwerk` instead of the abort message.
5. Every fixture has one loader, so replacing the lookup with `.first` passes all examples.
6. The two "fails" examples assert only `CommandFailed`, which any child crash satisfies. One of them passes on `master`.
7. No spec covers the abort path, a gem without a `LOADER` constant, or the extension layout (`foo-bar` → `lib/foo/bar.rb`).
8. `zeitwerk:all` output is asserted only by `/HTMLUtils::VERSION/`.

## Decisions

- **Lookup rule:** a loader belongs to the gem when one of its `dirs` is the gem's `lib` directory or lies below it. This covers `for_gem`, `for_gem_extension` and `push_dir` under `lib`.
- **More than one match:** `zeitwerk:validate` eager-loads all of them and `zeitwerk:all` lists all of them.
- **No match, or Zeitwerk not loaded:** abort with `Zeitwerk: no loader has a root directory under <lib>`.
- **Load path:** the child gets `-I <real lib path>` instead of `-Ilib`, so `root:` need not be the working directory.

## Global Constraints

- Run external commands only through `Gempilot::Shell`; no `system`, backticks or `Open3`.
- Specs use no stubs or mocks; they run the real rake tasks in a child process.
- Declare the object under test with `subject`.
- A spec that calls `FileUtils` more than once mixes it in (`include FileUtils`) and calls its methods bare.
- Every `rescue` and `ensure` sits inside an explicit `begin ... end`.
- RDoc is one or two plain sentences, then a real code example with its output.
- End each commit message with `Claude-Session: https://claude.ai/code/session_01NVL7F7nW9tgddQhiw4pxRd`.
- Work on branch `zeitwerk-validate-acronym-spec`; the PR is already open.

## Review Focus

- **A loader that was created but never set up:** `zeitwerk:validate` should fail, with Zeitwerk's own `SetupRequired` error. Pinned in Task 2, Step 1.
- **`lib` is itself a symlink:** covered by comparing real paths; the symlinked-root example in Task 2 exercises the same code.
- **Zeitwerk version floor:** neither gemspec sets one, and `all_expected_cpaths` needs a recent Zeitwerk. `master` already called it, so this plan leaves it alone.

---

### Task 1: Make the existing examples fail for the right reason

**Files:**
- Modify: `spec/gempilot/zeitwerk_task_spec.rb`

**Interfaces:**
- Produces: the fixture `let`s Task 2 overrides: `root`, `gem_name`, `require_path`, `module_name`, `entry_source`.

- [ ] **Step 1: Replace the fixture with one driven by `let`s**

Add `include FileUtils`. Replace `loader_definition` and `write_gem` with:

```ruby
let(:root) { Dir.pwd }
let(:gem_name) { "my_gem" }
let(:require_path) { gem_name }
let(:module_name) { "MyGem" }
let(:entry_source) do
  <<~RUBY
    require "zeitwerk"
    module #{module_name}
      LOADER = Zeitwerk::Loader.for_gem.tap(&:setup)
    end
  RUBY
end

def write_gem
  mkdir_p(root)
  Dir.chdir(root) do
    mkdir_p("lib/#{require_path}")
    File.write("#{gem_name}.gemspec", %(Gem::Specification.new { |s| s.name = "#{gem_name}" }))
    File.write("lib/#{require_path}.rb", entry_source)
    File.write("lib/#{require_path}/version.rb", %(module #{module_name}\n  VERSION = "1.0.0".freeze\nend\n))
  end
end

before do
  write_gem
  described_class.new(root:)
end
```

The acronym context overrides `entry_source` with the whole entry file (the `inflect("html_utils" => "HTMLUtils")` loader) instead of `loader_definition`.

- [ ] **Step 2: Tighten the assertions**

```ruby
# "when a file breaks the naming convention"
expect { task.invoke }
  .to raise_error(Gempilot::Shell::CommandFailed)
  .and output(/oops\.rb to define constant MyGem::Oops/).to_stderr_from_any_process

# acronym: "fails when a file defines its constant under the default inflection"
expect { task.invoke }
  .to raise_error(Gempilot::Shell::CommandFailed)
  .and output(/parser\.rb to define constant HTMLUtils::Parser/).to_stderr_from_any_process

# acronym zeitwerk:all
expect { task.invoke }
  .to output(%r{^HTMLUtils::VERSION\s+\S+/lib/html_utils/version\.rb$}).to_stdout_from_any_process

# conventional zeitwerk:all (replaces "runs ... not_to raise_error")
expect { task.invoke }
  .to output(%r{^MyGem::VERSION\s+\S+/lib/my_gem/version\.rb$}).to_stdout_from_any_process
```

Delete the acronym "reports success" example and make "passes when every file matches the gem's inflections" assert the output instead of `not_to raise_error`:

```ruby
expect { task.invoke }
  .to output(a_string_including("All files loaded successfully")).to_stdout_from_any_process
```

- [ ] **Step 3: Run the spec**

Run: `bundle exec rspec spec/gempilot/zeitwerk_task_spec.rb`
Expected: 8 examples, 0 failures.

- [ ] **Step 4: Commit**

```bash
git add spec/gempilot/zeitwerk_task_spec.rb
git commit -m "Assert Zeitwerk's own error in the zeitwerk task specs"
```

---

### Task 2: Select loaders by root directory

**Files:**
- Modify: `lib/gempilot/zeitwerk_task.rb`
- Test: `spec/gempilot/zeitwerk_task_spec.rb`

**Interfaces:**
- Consumes: the fixture `let`s from Task 1.
- Produces: nothing other tasks use; the rake task names and their output format are unchanged.

- [ ] **Step 1: Write the failing examples**

Add these contexts at the top level of the `describe`. Each needs `subject(:task)` set to the task it invokes.

```ruby
context "when a dependency also uses Zeitwerk" do
  let(:entry_source) do
    <<~RUBY
      require "zeitwerk"
      require_relative "../dep/other"
      module MyGem
        Zeitwerk::Loader.for_gem.setup
      end
    RUBY
  end

  before do
    mkdir_p("dep/other")
    File.write("dep/other.rb", %(module Other\n  Zeitwerk::Loader.for_gem.setup\nend\n))
    File.write("dep/other/thing.rb", "module Other; class Thing; end; end\n")
  end

  # zeitwerk:validate
  it "validates the gem's own files" do
    File.write("lib/my_gem/oops.rb", "module MyGem; class Correct; end; end\n")

    expect { task.invoke }
      .to raise_error(Gempilot::Shell::CommandFailed)
      .and output(/oops\.rb to define constant MyGem::Oops/).to_stderr_from_any_process
  end

  # zeitwerk:all
  it "lists only the gem's constants" do
    expect { task.invoke }
      .to output(/\A(?!.*Other::Thing).*MyGem::VERSION/m).to_stdout_from_any_process
  end
end

context "when the loader is rooted below lib with push_dir" do
  let(:entry_source) do
    <<~RUBY
      require "zeitwerk"
      module MyGem
        loader = Zeitwerk::Loader.new
        loader.push_dir("\#{__dir__}/my_gem", namespace: MyGem)
        loader.setup
      end
    RUBY
  end
  # zeitwerk:validate → output includes "All files loaded successfully"
  # zeitwerk:all      → output matches %r{^MyGem::VERSION\s+\S+/lib/my_gem/version\.rb$}
end

context "when the gem is an extension (foo-bar in lib/foo/bar.rb)" do
  let(:gem_name) { "foo-bar" }
  let(:require_path) { "foo/bar" }
  let(:module_name) { "Foo::Bar" }
  let(:entry_source) do
    <<~RUBY
      require "zeitwerk"
      module Foo
        module Bar
          Zeitwerk::Loader.for_gem_extension(Foo).setup
        end
      end
    RUBY
  end
  # zeitwerk:all      → output matches /^Foo::Bar::VERSION\s/
  # zeitwerk:validate → with lib/foo/bar/oops.rb defining Foo::Bar::Correct, raises CommandFailed
  #                     and stderr matches /oops\.rb to define constant Foo::Bar::Oops/
end

context "when root is a relative path containing a quote" do
  let(:root) { "o'brien" }
  # zeitwerk:validate → output includes "All files loaded successfully"
end

context "when root goes through a symlink" do
  let(:root) do
    File.symlink(".", "link")
    File.join(Dir.pwd, "link")
  end
  # zeitwerk:validate → output includes "All files loaded successfully"
end

context "when the gem does not use Zeitwerk" do
  let(:entry_source) { "module MyGem; end\n" }
  # zeitwerk:validate → raises CommandFailed and stderr matches
  #                     %r{Zeitwerk: no loader has a root directory under \S+/lib$}
end

context "when the gem's loader was never set up" do
  let(:entry_source) do
    <<~RUBY
      require "zeitwerk"
      module MyGem
        LOADER = Zeitwerk::Loader.for_gem
      end
    RUBY
  end
  # zeitwerk:validate → raises CommandFailed and stderr matches /Zeitwerk::SetupRequired/
end
```

- [ ] **Step 2: Run the spec to verify the new examples fail**

Run: `bundle exec rspec spec/gempilot/zeitwerk_task_spec.rb`
Expected: the Task 1 examples pass. These fail: push_dir (both), quote, symlink, "does not use Zeitwerk" (stderr is `uninitialized constant Zeitwerk`). The dependency, extension and never-set-up examples may already pass; they pin behaviour the rewrite must keep.

- [ ] **Step 3: Rewrite the lookup in `lib/gempilot/zeitwerk_task.rb`**

Remove `entry_file`, `find_loader_script`, `validate_script` and `all_script`. Both tasks call one private method:

```ruby
# Runs +script+ in a child Ruby with the gem's loaders in +loaders+.
def run_with_loaders(script)
  Shell.run(RbConfig.ruby, "-I", lib, "-e", LOADERS_SCRIPT + script, lib, project.require_path)
end

def lib = project.lib.realpath.to_s
```

`lib` is computed when the task runs, not when it is defined. The scripts are constants with no interpolation:

```ruby
LOADERS_SCRIPT = <<~'RUBY'.freeze
  lib, require_path = ARGV
  require require_path
  under_lib = ->(dir) { File.realpath(dir).then { |real| real == lib || real.start_with?("#{lib}/") } }
  loaders = defined?(Zeitwerk::Loader) ? ObjectSpace.each_object(Zeitwerk::Loader).select { |l| l.dirs.any?(&under_lib) } : []
  abort "Zeitwerk: no loader has a root directory under #{lib}" if loaders.empty?
RUBY

VALIDATE_SCRIPT = <<~'RUBY'.freeze
  loaders.each { |loader| loader.eager_load(force: true) }
  puts 'Zeitwerk: All files loaded successfully.'
RUBY

ALL_SCRIPT = <<~'RUBY'.freeze
  rows = loaders.flat_map { |loader| loader.all_expected_cpaths.to_a }.sort_by(&:last)
  width = rows.map { |_path, cpath| cpath.length }.max || 0
  rows.each { |path, cpath| puts format("%-#{width}s  %s", cpath, path) }
RUBY
```

Update the class RDoc to the project's style: say what the two tasks do, and show `rake zeitwerk:all` with one line of its output.

- [ ] **Step 4: Run the spec to verify it passes**

Run: `bundle exec rspec spec/gempilot/zeitwerk_task_spec.rb`
Expected: 0 failures.

- [ ] **Step 5: Run the full suite**

Run: `bundle exec rake`
Expected: Minitest, RSpec and RuboCop all pass.

- [ ] **Step 6: Commit and push**

```bash
git add lib/gempilot/zeitwerk_task.rb spec/gempilot/zeitwerk_task_spec.rb
git commit -m "Select the gem's Zeitwerk loaders by root directory"
git push
```

- [ ] **Step 7: Update the PR #31 description**

Use `gh pr edit 31 --body-file <file>`. Replace the "Change" section's entry-file snippet with the root-directory rule and the abort message, remove the extension-layout line from "Not covered", and end the body with `https://claude.ai/code/session_01NVL7F7nW9tgddQhiw4pxRd`.
