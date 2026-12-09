# rbs:stdlib — spec skeleton

Replaces `rbs:default_gems` with `rbs:stdlib`, which keeps `rbs_collection.yaml` listing exactly the stdlib a gem's `lib/` and `exe/` code requires.

```yaml
# Terms
#   stdlib library — a name rbs collection treats as stdlib: RBS::Collection::Sources::Stdlib
#                    .instance.has?(name, nil) in the bundle that runs rake
#                    (e.g. "socket", "io-console", "net-http", "pathname"),
#                    minus what rbs retired: LockfileGenerator::ALUMNI_STDLIBS keys (logger, net-smtp,
#                    bigdecimal, csv, cgi, base64, ...), "bigdecimal-math" and "set" (now core). rbs warns about those
#                    entries and asks for them to be deleted; their gems resolve through Gemfile.lock.
#                    This is the ONLY membership test, for adding AND removing.
#                    RubyGems' default gem list is no longer consulted for membership.
#   library name   — what a require path maps to: the first of these that is a stdlib library
#                      1. Gem.find_default_spec(path)&.name           (RubyGems: default gems)
#                      2. Gem::Specification.find_by_path(path)&.name (RubyGems: bundled/installed gems)
#                      3. the path's hyphenated prefixes, longest first (a/b/c → a-b-c, a-b):
#                         rbs's names for libraries that are not gems (cgi/escape → cgi-escape)
#                      4. the path's first segment (socket, digest: not gems at all)
#                    none matches → the require is not stdlib and is left out.
#
# Probed with Ruby 4.0.10 and rbs 4.2.0:
#   path            → library name    stdlib library?
#   "json"          → json            yes
#   "json/add/core" → json            yes
#   "io/console"    → io-console      yes   (first segment "io" is WRONG)
#   "net/http"      → net-http        yes   (first segment "net" is WRONG)
#   "digest/sha2"   → digest          yes   (no default spec; first-segment fallback)
#   "yaml"          → yaml            yes   (default gem)
#   "random/formatter" → random-formatter yes
#   "cgi/escape"    → cgi-escape      yes   (not a gem; rbs's hyphenated name)
#   "net/smtp"      → net-smtp        no    (retired by rbs: bundled gem)
#   "logger"        → logger          no    (retired by rbs: bundled gem)
#   "bigdecimal/math" → bigdecimal / bigdecimal-math  no (both retired by rbs)
#   "socket"        → socket          yes   (not a default gem)
#   "pathname"      → pathname        yes   (not a default gem)
#   "tsort"         → tsort           yes
#   "English"       → english         no    (rbs ships no stdlib/english)
#   "ruby2_keywords"→ ruby2_keywords  no
#   "rake"          → rake            no
#
# Storage: rbs_collection.yaml at the task root, YAML, top-level key "gems:" holding
# a list of maps. A "plain" entry is exactly { "name" => <string> }. Every other key
# in the file (sources, path, ...) is written back unchanged. When nothing is added or
# removed the file is not written, so its comments and formatting stay as they are.
# When it is written, YAML.dump drops comments (a known limit).
# Owner: Gempilot::RBSCollection#sync_stdlib(required, stdlib:) → [added, removed].
#
# Output (stdout, plain text, one line per change, added first):
#   "Added json to rbs_collection.yaml"
#   "Removed erb from rbs_collection.yaml: no file in lib/ or exe/ requires it"
# No change → no output.
#
# Invalid file → Gempilot::RBSCollection::Invalid, message "<path>: <problem>, got <value.inspect>":
#   top level not a map  → "the file must be a map of settings"
#   gems: not a list     → '"gems" must be a list of entries like "- name: json"'
#   gems entry not a map → 'each "gems" entry must be a map like "name: json"'
#
# A source Prism cannot parse → Gempilot::StdlibRequires::ParseError,
#   message "<path relative to root>:<line>: <prism message>". Its requires are never dropped silently.
# If rbs is not in the bundle, the LoadError from require "rbs" propagates (rbs:collection:init
# would fail the same way). No custom message.

unit_specs:
  Gempilot::RBSStdlib:
    # Role: answers whether a name is a stdlib library, the way rbs collection does.
    # Data source: RBS::Collection::Sources::Stdlib.instance.has?(name, nil); requires rbs lazily.
    # Sole stdlib authority; RBSTask passes one instance to StdlibRequires and RBSCollection.
    "#include?":
      - true for "socket", "pathname", "io-console", "net-http", "cgi-escape", "random-formatter", "json"
      - false for "english", "ruby2_keywords", "rake", "io", "net"
      - false for "logger", "net-smtp", "bigdecimal", "csv", "bigdecimal-math"   # retired
    "#retired?":
      - true for "logger", "bigdecimal-math", "set"; false for "json"

  Gempilot::StdlibRequires:
    # new(root, stdlib:) — stdlib answers include?(name): an RBSStdlib, or an Array in specs.
    # Scans root/lib/**/*.rb (files only) and root/exe/* files whose first line is a ruby shebang.
    # Counts only `require "<literal>"` with no receiver, at ANY depth.
    "#names":
      # each case writes lib/my_gem.rb with the given source; expected value is exact
      - 'require "json"'                      → ["json"]
      - 'require "json/add/core"'             → ["json"]
      - 'require "io/console"'                → ["io-console"]
      - 'require "net/http"'                  → ["net-http"]
      - 'require "digest/sha2"'               → ["digest"]
      - 'require "socket"'                    → ["socket"]
      - 'require "yaml"'                      → ["yaml"]
      - 'require "random/formatter"'          → ["random-formatter"]
      - 'require "cgi/escape"'                → ["cgi-escape"]
      - 'require "net/smtp"'                  → []
      - 'require "logger"'                    → []
      - 'require "bigdecimal/math"'           → []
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
      - socket required only from lib/my_gem/parser.rb → includes "socket"
      - new(root, stdlib: ["json"]) with json and socket required → ["json"]  # uses what it is given
      - lib/my_gem/types.rb is a directory → skipped, no crash
      - lib/my_gem/broken.rb with a syntax error → raises ParseError starting "lib/my_gem/broken.rb:"
      - exe/my_gem with "#!/usr/bin/env ruby\nrequire \"optparse\"" → ["optparse"]
      - exe/my_gem that is a shell script (not valid Ruby) → []  # skipped, not parsed
      - exe/my_gem that is a binary (starts "\x7FELF") → []      # skipped, not parsed
      - exe/support/ directory beside exe/my_gem → ["optparse"]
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
      - prints "Added json to rbs_collection.yaml"
    lib requires io/console and net/http:
      - gem_names includes "io-console" and "net-http"
      - gem_names includes neither "io" nor "net"
    lib requires socket:
      - gem_names includes "socket"
    run twice:
      # reenable the task between runs
      - the file bytes after run 2 equal the bytes after run 1
    collection already lists exactly what lib requires, with a comment:
      # "# Keep this comment\npath: .gem_rbs_collection\ngems:\n  - name: json\n"
      - file bytes unchanged (comment kept)
      - prints nothing
    collection lists json and logger, lib requires json and logger:
      - gem_names == ["json"]
      - prints "Removed logger from rbs_collection.yaml: rbs no longer ships it as stdlib"
    collection lists cgi-escape, lib requires cgi/escape:
      - gem_names == ["cgi-escape"]
    invalid file:
      - "gems: json"     → raises RBSCollection::Invalid naming the file and "json"
      - "gems:\n  - json" → raises RBSCollection::Invalid naming the file and "json"
      - "- name: json"   → raises RBSCollection::Invalid naming the file
    rbs:default_gems is not defined

    with an existing list:
      # gems: [{name: json}, {name: erb}, {name: io-console},
      #        {name: tsort, ignore: true}, {name: steep}, {name: json-schema-x, ignore: true}]
      # lib requires json and io/console
      - keeps "json" exactly once
      - keeps "io-console"                       # regression: was deleted every run
      - removes "erb"                            # plain, stdlib library, not required
      - prints "Added socket ..." then "Removed erb from rbs_collection.yaml: no file in lib/ or exe/ requires it"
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
  - RBSTask class RDoc says rake setup keeps rbs_collection.yaml listing exactly the stdlib the gem
    requires, that an entry with any key besides name is kept, and shows a real rake setup run
  - rake desc for rbs:setup: "Sync rbs_collection.yaml with the stdlib the gem requires, then install the collection"
  - StdlibRequires RDoc example is real: a lib/my_gem.rb requiring "io/console" and "json"
    and its actual output ["io-console", "json"]
  - rake desc for rbs:stdlib: "Sync rbs_collection.yaml with the stdlib the gem's code requires"

cleanup:
  - env_spec: delete the "loaded gems" describe (it only guarded removed #default_gems)
  - delete Rubygems::Env, its sig, and its spec (nothing calls it)
  - sig/ updated for RBSStdlib (with the _Membership interface), RBSCollection and StdlibRequires

# Out of scope
#   - requires computed at runtime, autoload, Kernel.require with a receiver
#   - stdlib needed only by spec/, test/ or sig/: such an entry is removed unless it has a
#     key besides name (the documented way to keep it)
#   - keeping YAML comments when the file does change
```
