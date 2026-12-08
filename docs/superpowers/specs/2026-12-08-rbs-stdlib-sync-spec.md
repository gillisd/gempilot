# rbs:stdlib — spec skeleton

Fixes every PR #32 review finding. Replaces `rbs:default_gems` with `rbs:stdlib`.

```yaml
# Terms
#   stdlib library — a directory name under the rbs gem's stdlib/ in the bundle that
#                    runs rake (e.g. "socket", "io-console", "net-http", "pathname").
#                    This is the ONLY membership test, for adding AND removing.
#                    RubyGems' default gem list is no longer consulted for membership.
#   library name   — what a require path maps to:
#                      Gem.find_default_spec(path)&.name, else the path's first segment
#                    then kept only if it is a stdlib library.
#
# Probed on this machine (Ruby 4.0, rbs in Gemfile.lock):
#   path            → library name    stdlib library?
#   "json"          → json            yes
#   "json/add/core" → json            yes
#   "io/console"    → io-console      yes   (first segment "io" is WRONG)
#   "net/http"      → net-http        yes   (first segment "net" is WRONG)
#   "digest/sha2"   → digest          yes   (no default spec; first-segment fallback)
#   "socket"        → socket          yes   (not a default gem)
#   "pathname"      → pathname        yes   (not a default gem)
#   "tsort"         → tsort           yes
#   "English"       → english         no    (rbs ships no stdlib/english)
#   "ruby2_keywords"→ ruby2_keywords  no
#   "rake"          → rake            no
#
# Storage: rbs_collection.yaml at the task root, YAML, top-level key "gems:" holding
# a list of maps. A "plain" entry is exactly { "name" => <string> }. Every other key
# in the file (sources, path, ...) is written back unchanged.
#
# Output: the task prints nothing (same as today). Reporting added/removed names is
# out of scope.
# If rbs is not in the bundle, Gem::MissingSpecError propagates (rbs:collection:init
# would fail the same way). No custom message.

unit_specs:
  Gempilot::RBSStdlib:
    # Role: lists the stdlib libraries the bundle's rbs ships signatures for.
    # Data source: Gem::Specification.find_by_name("rbs").gem_dir + "/stdlib", child dir names.
    # Sole source of the stdlib set; StdlibRequires and RBSTask both receive it, neither recomputes it.
    "#names":
      - includes "socket", "io-console", "net-http", "pathname", "json"
      - excludes "english", "ruby2_keywords", "rake"
      - is sorted

  Gempilot::StdlibRequires:
    # new(root, stdlib:) — stdlib is RBSStdlib#names, passed in, used verbatim.
    # Scans root/lib/**/*.rb and root/exe/* (files only) with Prism.
    # Counts only `require "<literal>"` with no receiver, at ANY depth.
    "#names":
      # each case writes lib/my_gem.rb with the given source; expected value is exact
      - 'require "json"'                      → ["json"]
      - 'require "json/add/core"'             → ["json"]
      - 'require "io/console"'                → ["io-console"]
      - 'require "net/http"'                  → ["net-http"]
      - 'require "digest/sha2"'               → ["digest"]
      - 'require "socket"'                    → ["socket"]
      - 'require "English"'                   → []
      - 'require "ruby2_keywords"'            → []
      - 'require "rake"'                      → []
      - 'require_relative "json"'             → []
      - 'name = "json"; require name'         → []
      - 'def load! = require("json")'         → ["json"]
      - 'require "json" if ENV["X"]'          → ["json"]
      - "begin\n  require \"socket\"\nrescue LoadError\nend" → ["socket"]
      - 'require "socket"' + 'require "json"' + 'require "io/console"' → ["io-console", "json", "socket"]  # sorted
      - json required from lib/my_gem.rb AND lib/my_gem/parser.rb → ["json"]  # once
      - exe/my_gem with "#!/usr/bin/env ruby\nrequire \"optparse\"" → ["optparse"]
      - exe/my_gem that is a shell script ("#!/bin/sh\necho hi") → []  # no crash
      - spec/my_gem_spec.rb requiring json, nothing in lib/ → []

integration_specs:
  # Harness: Pathname.pwd is a fresh tmpdir (spec_helper isolation). Each example
  # writes a Gemfile with rbs, runs `bundle lock --local`, writes lib/my_gem.rb,
  # then invokes real rake tasks via Gempilot::RBSTask.new(root: Pathname.pwd)
  # declared as subject(:rbs_task). No stubs. Assertions re-read rbs_collection.yaml
  # with gem_names(collection) after the task runs.

  rbs:stdlib:
    # rbs:stdlib depends on rbs:collection:init (writes the default yaml if missing).
    # rbs:default_gems no longer exists.
    with no rbs_collection.yaml, lib requires json:
      - gem_names lists "json"
      - gem_names size grows by exactly 1 vs the yaml init writes
      - leaves out "tsort" (in Gemfile.lock, not required)
      - leaves out "ruby2_keywords" (default gem, not required, not stdlib library)
      - keeps every non-"gems" key init wrote, unchanged
    lib requires io/console and net/http:
      - gem_names includes "io-console" and "net-http"
      - gem_names includes neither "io" nor "net"
    lib requires socket:
      - gem_names includes "socket"
    run twice:
      # reenable the task between runs
      - the file bytes after run 2 equal the bytes after run 1

    with an existing list:
      # gems: [{name: json}, {name: erb}, {name: io-console},
      #        {name: tsort, ignore: true}, {name: steep}, {name: json-schema-x, ignore: true}]
      # lib requires json and io/console
      - keeps "json" exactly once
      - keeps "io-console"                       # regression: was deleted every run
      - removes "erb"                            # plain, stdlib library, not required
      - keeps {name: tsort, ignore: true} unchanged   # entry has its own settings
      - keeps "steep"                            # not a stdlib library
      - preserves the order of kept entries; added names go after them
    existing list where the required gem carries settings:
      # gems: [{name: json, ignore: true}]; lib requires json
      - keeps {name: json, ignore: true} and does not add a second json
    rbs_collection.yaml whose "gems:" is null:
      - writes gems: [{name: json}]
    rbs_collection.yaml that is empty:
      - writes gems: [{name: json}]
    nested project:
      # outer dir has lib/outer.rb requiring erb; task root is outer/my_gem whose lib requires json
      - nested gem_names includes "json"
      - nested gem_names excludes "erb"

  rbs:setup:
    # rbs:setup → rbs:stdlib → rbs:collection:init, then rbs:collection:install
    lib requires json and io/console:
      - rbs_collection.yaml lists "json" and "io-console"
      - rbs_collection.lock.yaml pins "json" and "io-console"
      - .gem_rbs_collection exists

docs:
  - CLAUDE.md Architecture and Generated Gem Features mention rbs:stdlib, not rbs:default_gems,
    and describe membership as "the stdlib rbs ships signatures for"
  - RBSTask class RDoc says rake setup writes rbs_collection.yaml
  - StdlibRequires RDoc example is real: a lib/my_gem.rb requiring "io/console" and "json"
    and its actual output ["io-console", "json"]
  - rake desc for rbs:stdlib: "Sync rbs_collection.yaml with the stdlib the gem's code requires"

cleanup:
  - env_spec: delete the "loaded gems" describe (it only guarded removed #default_gems)
  - Rubygems::Env#all_default_gems stays only if something still calls it; otherwise delete it,
    its sig, and its spec
  - sig/ updated for RBSStdlib and StdlibRequires#initialize(root, stdlib:)

# Out of scope
#   - requires computed at runtime, autoload, Kernel.require with a receiver
#   - reporting what changed to the terminal
#   - stdlib needed only by spec/ or test/
#   - Rubygems::Env changes beyond the cleanup above
```
