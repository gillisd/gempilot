# PR #42 review: glob gem files only when git lists nothing

- **PR:** [gillisd/gempilot#42](https://github.com/gillisd/gempilot/pull/42), branch `gemspec-glob-fix`, commit `2eedd35`
- **Reviewers:** code and CLAUDE.md compliance, test coverage, comment accuracy, silent failures
- **Date:** 2027-01-01

PR #42 brings the fixes from #41's review to `master`. #41 was merged at `6eaed58`, before those fixes were pushed, so 0.5.1 shipped without them. The PR changes both gemspecs (`gempilot.gemspec` and the generated-gem template `data/templates/gem/gemspec.erb`) to work in three steps:

1. List every tracked file with `git ls-files -z`.
2. If that list is empty, glob the disk under the gemspec's directory.
3. Keep paths that are a `runtime_paths` entry, or sit under one, and are real files.

**Verdict: not ready to merge.** The `File.file?` check in step 3 brings in a new silent failure, described below. Everything else passes:

- Full `bundle exec rake`: 103 runs and 741 examples with 0 failures, and RuboCop is clean. RuboCop also passes on a gemspec rendered from the template.
- 3 of the new specs fail against `master`'s gemspecs, so they catch the original bug.

## Critical

### The existence check hides tracked files that are missing

*Silent failures. Introduced by this PR.* (`gempilot.gemspec:20-23`, `data/templates/gem/gemspec.erb:18-21`)

On `master`, git's list went straight into `spec.files`. RubyGems then refused to build when a listed path was missing (`Gem::InvalidSpecificationException: ... are not files`). This PR filters git's list through `File.file?`, so such a path is dropped without a word and the build succeeds.

| Scenario | `master` | This PR |
| --- | --- | --- |
| Tracked `lib/<gem>.rb` deleted, deletion not committed | build fails | builds without it |
| Tracked `LICENSE.txt` deleted | build fails | builds without it |
| Sparse checkout that leaves out part of `lib/` | build fails | builds without those files |
| Tracked `exe/<gem>` missing | build fails | builds and installs with no executable |
| Tracked symlink whose target is missing | builds, with a symlink warning | builds, no warning |

In each case the gem reaches RubyGems and fails for its users, with `LoadError` or a missing command.

**Fix:** check for existence only on the glob side, where its real job is to drop directories, and pass git's list through the allowlist unchanged. Use `Pathname` for the path handling: `Pathname(__dir__)` for the root, `Pathname#glob` and `#directory?` for the fallback, and `Pathname#descend` to take each path's top-level part for the allowlist check.

## Important

### gempilot's own gemspec has no test for the bug this PR fixes

*Test coverage, rated 7.* The two gemspecs are kept in step by hand, but only the template is tested for "git tracks files, but none under the allowlist". Breaking that rule in `gempilot.gemspec` alone would pass every spec.

The PR description also says removing `chdir: __dir__` fails a spec. That is true for the template, but no spec fails when it is removed from `gempilot.gemspec`: the only example that loads it from another folder runs without git.

**Fix:** add a git context to `spec/gemspec_spec.rb` covering untracked `lib/` and a load from another folder, and correct the PR description.

### Nothing tests the prefix boundary

*Test coverage, rated 6.* No fixture path starts with an allowlist name without a `/` after it. So `start_with?(path)` in place of `start_with?("#{path}/")` would pass every spec while shipping `signing_key.pem` (matches `sig`), `data.txt` (matches `data`), `lib.rb` or `libfoo/` (match `lib`), and `examples/` (matches `exe`).

**Fix:** add those look-alikes to the fixtures, in both the git and the no-git contexts.

### The spec helper swallows a gemspec's warnings when it loads

*Silent failures. Test helper only.* `spec/support/gemspec_files.rb` sends the child process's stderr into a `StringIO` and prints it only when the load fails. A deprecation warning from a gemspec that loads fine is lost.

**Fix:** pass the captured text on to stderr after a successful load.

### The comments and docs say more than the code does

*Comment accuracy.*

- The template comment `# The files the gem ships. Add any other directory your gem reads at runtime.` leaves out three things:
  - Entries are top-level names with no trailing slash. `"data/"` silently ships nothing.
  - Only files git tracks under those names ship.
  - The list also holds `sig` and `LICENSE.txt`, which are not read at runtime.
- `CLAUDE.md:59` says "every file on disk when git lists none", but the glob skips dotfiles. "Git lists none" also covers a gem folder with nothing tracked inside a larger repo, and a git error.
- `README.md:115` doesn't say when the glob is used.
- In the `spec/support/gemspec_files.rb` header, the example outputs hold only for a gem made with `--no-exe`. The `from:` example shows a description instead of its output.
- The PR description says "ships nothing untracked". That holds only when the gem's own folder tracks something. A gem folder with nothing tracked, inside a larger repo, still globs, as it did before #41.

## Decisions for the maintainer

| Question | Options | Recommendation |
| --- | --- | --- |
| `README.md` or `LICENSE.txt` missing, with no git repo | Leave it out (this PR), or fail the build as before #41 | Leave it out. Building without git is rare, and the fallback then packages what is on disk. |
| A repo that tracks only non-runtime files | Build an empty gem (RubyGems warns "no files specified"), or raise in the gemspec | Build it. Raising would make `bundle install` fail in a fresh repo where nothing is added yet, and an empty gem beats 0.5.1's shipping of untracked files. |
| Dotfiles under runtime paths | Git ships them (`data/templates/new/.keep`) and the glob skips them; or add `File::FNM_DOTMATCH` so both agree | Add the flag. The allowlist still removes everything outside it. |

## Minor and pre-existing, not fixed here

- With no git repo, a symlinked top-level `lib/` isn't globbed, because `**/*` doesn't follow symlinked directories.
- Submodules are left out, as before.
- A `puts` in a gemspec shows up as a file name in the spec helper's output.
- Git errors are thrown away (`err: IO::NULL`, exit status unchecked), so a "dubious ownership" error or a corrupt index falls back to the glob. A missing git binary makes the gemspec fail to load. Both behave the same as before #41.
- The legacy Minitest assertions in `test/gempilot/cli/gem_scaffold_test.rb` check the template's source text. The RSpec behaviour tests now cover the same ground.

## What the PR does well

- It follows CLAUDE.md: RSpec only, `Gempilot::Shell` for every command in the specs, and the FileUtils mixin rule.
- The specs load the real gemspec in an unbundled child process and compare exact file lists.
- The `from:` examples catch gemspecs that depend on the current directory instead of `__dir__`.
- Awkward paths behave correctly: look-alike prefixes, spaces, newlines and non-ASCII names.
- The spec helper now shows why a gemspec failed to load, instead of an empty message.

## Plan

1. Fix the critical item with `Pathname`, test first.
2. Fix the four important items, and add `File::FNM_DOTMATCH`.
3. Correct the PR description.
4. Run the full `bundle exec rake`, then push to #42.

## Resolution

Fixed on `gemspec-glob-fix` after this review. The full `bundle exec rake` passes: 103 runs and 748 examples with 0 failures, and RuboCop is clean.

| Finding | Fix | Test |
| --- | --- | --- |
| Missing tracked files dropped quietly | Git's list passes through the allowlist unchanged, so RubyGems refuses a missing file. Only the glob drops directories. Path handling uses `Pathname`: `Pathname(__dir__)`, `#glob`, `#directory?`, `#relative_path_from`, and `#descend` for the top-level part. | "lists a tracked file that is missing, so the build refuses it", in both specs |
| gempilot's gemspec untested for the fixed bug | `spec/gemspec_spec.rb` has git contexts: every file tracked, and no runtime files tracked | "ships nothing untracked"; "ships the same files when loaded from another directory" fails if `chdir: root` is removed |
| No prefix-boundary test | Fixtures include `signing_key.pem`, `data.txt`, `lib.rb`, `libfoo/x.rb`, `examples/demo.rb` and `README.md.bak`. The `#descend` check compares whole top-level names. | A `start_with?(path)` check fails 5 examples |
| Helper swallowed warnings | A successful load passes captured warnings to stderr; a failed load puts them in the error | Checked by hand with a warning gemspec and a raising gemspec |
| Comments said more than the code | New template comment, `CLAUDE.md` and README lines, and the helper's RDoc describe the actual rules | n/a |
| Dotfiles (decision) | The glob uses `File::FNM_DOTMATCH`, so both sources ship `data/templates/new/.keep` | The no-git examples expect the dotfiles |

Two changes came out of the fixes:

- **Conditional `require "pathname"` in the template.** Generated gems may target a Ruby before 4.0, where `Pathname` is not core, so the template writes the require only for those. On Ruby 4 RuboCop flags it as redundant (`Lint/RedundantRequireStatement`), and the e2e suite caught that. `gempilot.gemspec` needs no require, since gempilot itself requires Ruby 4.0. Tested by "the pathname require" examples.
- **Legacy test.** `test_gemspec_has_glob_fallback` checked the template for `Dir.glob`. It now checks for `.glob(`, because the change made the old assertion wrong. The RSpec examples cover the fallback's behaviour.

The other two decisions stand as recommended: a missing `README.md` or `LICENSE.txt` with no git repo is left out, and a repo that tracks no runtime files builds an empty gem.
