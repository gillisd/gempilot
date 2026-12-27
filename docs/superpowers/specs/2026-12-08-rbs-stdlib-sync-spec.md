# rbs:stdlib — spec skeleton

Replaces `rbs:default_gems` with `rbs:stdlib`, which keeps `rbs_collection.yaml` listing exactly the stdlib a gem's `lib/` and `exe/` code requires.

```yaml
# Terms
#   stdlib library — a name rbs collection treats as stdlib: RBS::Collection::Sources::Stdlib
#                    .instance.has?(name, nil) in the bundle that runs rake
#                    (e.g. "socket", "io-console", "net-http", "pathname"),
#                    minus what rbs retired: LockfileGenerator::ALUMNI_STDLIBS keys (logger, net-smtp,
#                    bigdecimal, csv, cgi, base64, ...), "bigdecimal-math" and "kconv" (deprecated) and "set"
#                    (now core), the names rbs's assign_stdlib handles by hand. rbs logs about
#                    those entries (warn or info) and asks for them to be deleted, or for the gem to be added
#                    to the program's dependencies; bundled gems resolve through Gemfile.lock.
#                    This is the ONLY membership test, for adding AND removing.
#                    RubyGems' default gem list is no longer consulted for membership.
#   library name   — what a require path maps to, RBSStdlib#resolve(path): the first of these that is a
#                    stdlib library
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
#   "net/https"     → net-http        yes   (only RubyGems names it: no prefix or first segment is stdlib)
#   "optionparser"  → optparse        yes   (only RubyGems names it)
#   "socket"        → socket          yes   (not a default gem)
#   "pathname"      → pathname        yes   (not a default gem)
#   "tsort"         → tsort           yes
#   "error_highlight" → error_highlight no  (rbs ships no stdlib/error_highlight)
#   "ruby2_keywords"→ ruby2_keywords  no
#   "rake"          → rake            no
#
# Storage: rbs_collection.yaml at the task root, YAML, top-level key "gems:" holding
# a list of maps. A "plain" entry is exactly { "name" => <string> }. Every other key
# in the file (sources, path, ...) is written back unchanged. When the gems: list is
# unchanged the file is not written, so its comments and formatting stay as they are.
# When it is written, only the gems: list's text changes (RBSCollection::GemsEdit), so the file's
# comments and other settings stay. Each dropped entry's lines go, from its dash (even on a line of
# its own) to its last line, with the comment lines indented under it; other comment lines stay. An
# entry's last line is that of its last key or value with text: a value the text leaves out has none.
# New entries follow the last entry, after its indented comments, at the dashes' column. An emptied
# list becomes "gems: []", keeping a list's tag or anchor (a null's tag or anchor goes with it). A
# null or bracketed list becomes a block list two spaces past its key's column, with every comment
# from its replaced text (inside a list's brackets, between and within its entries, or between a
# null's tag or anchor and its value) above its entries at that column; a null or bracketed list
# that starts a line of its own, with nothing that stays before it, is replaced line for line, its
# comments kept. A file without
# gems: gets the list at the end of its document, before a "..." marker if it has one, at its
# settings' column. Lines are counted as libyaml counts them (RBSCollection::TextLines: LF, CR LF,
# a lone CR, NEL, LS and PS); added lines end with the file's first CR LF, CR or LF, and a line
# break is added before them only when they go after a last line that has none and stays. The
# file's bytes (RBSCollection::FileText) are read as rbs reads them when Ruby has no default_internal:
# converted from the locale's encoding, as Psych converts them, or taken as UTF-8 when they don't
# convert. So gempilot refuses what rbs can't read (as a UTF-8 file under ISO-8859-1 whose bytes
# convert to C1 controls), as dd00ee0 did. With a default_internal, rbs's own read converts the
# bytes to it first and raises on bytes that don't convert, as dd00ee0's did; gempilot reads them
# as above, so it writes a file rbs couldn't read before and still can't. A write uses the first of
# these whose bytes rbs reads as exactly the new text: the
# file's own bytes before and after the part that changed, with that part in the encoding the bytes
# were read in; the whole text in that encoding (in Big5-HKSCS, Ruby splits some characters
# otherwise than it converts them, so kept bytes can decode to another text); the whole text in the
# locale's encoding (a UTF-8 file read as UTF-8 only because some bytes don't convert may convert
# once the edit drops them); the whole text in UTF-8. When rbs would read none of them as the new
# text (as for an entry with a character the locale's encoding lacks, under a locale such as
# ISO-8859-1 from which every byte, so also its UTF-8 bytes, converts), the file is written whole
# with YAML.dump, in the first of those bytes rbs reads as the dump, or else in UTF-8, as dd00ee0
# wrote it. The edited text must read
# back, through every check below, as exactly the new
# settings; otherwise the settings are written whole with YAML.dump, which drops comments. This
# happens, for example, for gems: given by a merge key, an explicit "? gems" key whose block list
# starts on its ":" line or that has no value, a flow-style top-level map, a file that ends in a
# block scalar with no line break when lines must be added after it (ending its line would change
# the scalar), and a "|+" block scalar in an entry when the lines after it change (it keeps the
# blank lines that follow it).
# It is written in place, as Bundler
# writes Gemfile.lock and rbs its lockfile, so it keeps its inode, owner, group, permissions, hard
# links and ACLs, and a read-only file raises Errno::EACCES. A write cut off between truncating and
# writing leaves the file empty, which the next run refuses as empty.
# Owners: Gempilot::StdlibSync.new(collection, requires:, stdlib:).call → its changes, applied, then the
# collection saved (RBSCollection::Addition / Removal / Deduplication; each #to_s is an output line).
# Gempilot::RBSCollection is the gems: list (RBSCollection::Entry values, equal by settings); its #save
# writes only a list that differs from the file's. RBSCollection::SettingsFile reads the file and
# writes it in place; RBSCollection::SettingsText reads the settings from its text, raises Invalid
# and gives the text with a new gems: list; RBSCollection::GemsEdit edits that list in the text;
# RBSCollection::Outline inspects the YAML's shape and finds a top-level setting's nodes.
#
# Output (stdout, plain text, one line per change: additions, then removals, then deduplications):
#   "Added json to rbs_collection.yaml"
#   "Removed erb from rbs_collection.yaml: no Ruby file in lib/ or exe/ requires it"
#   "Removed logger from rbs_collection.yaml: rbs no longer ships it as stdlib"
#   "Removed 1 repeated json entry from rbs_collection.yaml"   (a required library's plain
#   entry repeated; plain entries for gems that are not stdlib are left as they are)
#   with stdlib_exclude set, GemRequires#to_s is "lib/ or exe/ outside stdlib_exclude", so the
#   unrequired reason reads "no Ruby file in lib/ or exe/ outside stdlib_exclude requires it"
# YAML is read the way rbs reads it: rbs calls YAML.load, which Psych makes YAML.safe_load
# permitting Symbol, and gempilot calls YAML.safe_load(text, permitted_classes: [Symbol]).
# No change → no output.
#
# Invalid file → RBSCollection::SettingsText raises Gempilot::RBSCollection::Invalid,
#   message "<path>: <problem>, got <value.inspect>":
#   top level not a map  → "the file must be a map of settings"
#   gems: not a list     → '"gems" must be a list of entries like "- name: json"'
#   gems entry not a map → 'each "gems" entry must be a map like "name: json"'
#   empty, null or false → "the file is empty: restore it, or delete it so rbs collection init writes a fresh one"
#   YAML rbs does not load: anything other than a syntax error that its loader raises, such as an
#                          alias, a class such as Date, !!float abc, !!str on a map, or nesting
#                          deeper than its stack (a SystemStackError)
#                          → "the file holds YAML that rbs does not load"   (value: Psych's message)
#   several documents    → "the file must hold one YAML document"   (value: the count; counted
#                          before loading, which reads only the first document)
#   an ordered map (!!omap) → "the file must not use ordered maps (!!omap), which Psych loads keeping
#                          one key and value per entry: write a plain map instead"
#                          (value: the tags found on lists, at any depth; Psych loads a string
#                          tagged !!omap as a string, so it is not counted)
#   a key given twice in a map → "each setting must appear once"    (value: the repeated keys;
#                          every map of the first document is checked, top level and nested, even
#                          when nothing needs writing, so the result does not depend on the gem's
#                          requires; keys are compared as rbs loads them, so "1" and 1 differ,
#                          'gems' and gems match, and a list key given twice is refused; a merge
#                          key counts the keys of what it merges in, since Psych merges them over the
#                          keys before it. A merge key is decided as Psych decides one: a key that
#                          loads as "<<", not tagged !!str, whose value loads as a map or as a list
#                          of maps; any other << is a plain key)
#   The last three would otherwise lose content on rewrite: rbs reads only the first document,
#   one key and value of each ordered-map entry, and the last of repeated keys.
#   a byte order mark that keeps the YAML from parsing → "the file starts with a byte order mark,
#                          which makes rbs read only part of it: remove the mark"   (value: the mark;
#                          libyaml counts the mark as a column, so keys on the first line sit one
#                          column past the rest, and rbs's YAML.load reads only up to where parsing
#                          stops. Raised only when the text parses without the mark; a mark before a
#                          comment parses, and is read and kept)
#   YAML that does not parse → Psych::SyntaxError, whose message names the file.
#
# A source Prism cannot parse → Gempilot::GemRequires::ParseError,
#   message "<path relative to root>:<line>: <prism message>". Its requires are never dropped silently.
# Excluding files: RBSTask.new(stdlib_exclude: glob or [globs]) → GemRequires.new(root, exclude: glob or [globs]).
#   Globs are relative to root, matched with File.fnmatch?(glob, path, FNM_PATHNAME | FNM_EXTGLOB).
#   An excluded file is never parsed, so it cannot raise ParseError (e.g. an ERB template saved as .rb).
# If rbs is not in the bundle, the LoadError from require "rbs" propagates (rbs:collection:init
# would fail the same way). No custom message.

unit_specs:
  Gempilot::RBSStdlib:
    # Role: answers whether a name is a stdlib library, the way rbs collection does.
    # Data source: RBS::Collection::Sources::Stdlib.instance.has?(name, nil); requires rbs lazily.
    # Sole stdlib authority, held only by StdlibSync, which also names the gem's require paths with it.
    "#include?":
      - true for "socket", "pathname", "io-console", "net-http", "cgi-escape", "random-formatter", "json"
      - false for "error_highlight", "ruby2_keywords", "rake", "io", "net"
      - false for "logger", "net-smtp", "bigdecimal", "csv", "bigdecimal-math"   # retired
    "#retired?":
      - true for "logger", "bigdecimal-math", "kconv", "set"; false for "json"
    "#resolve":
      # the library name of a require path; expected value is exact
      - "json" and "json/add/core"            → "json"
      - "io/console"                          → "io-console"
      - "net/http" and "net/https"            → "net-http"   # net/https: only RubyGems names it
      - "optionparser"                        → "optparse"   # only RubyGems names it
      - "digest/sha2"                         → "digest"
      - "socket"                              → "socket"
      - "yaml"                                → "yaml"
      - "random/formatter"                    → "random-formatter"
      - "cgi/escape"                          → "cgi-escape"
      - "net/smtp", "logger", "bigdecimal/math" → nil        # retired by rbs
      - "error_highlight", "ruby2_keywords", "rake", "my_gem/version" → nil

  Gempilot::GemRequires:
    # new(root, exclude: []) — exclude is one glob or a list. The paths the gem's own code requires; it knows nothing of stdlib.
    # Scans root/lib/**/*.{rb,rake} (files only) and root/exe/* files whose first line matches
    # /\A#!.*ruby/ (env ruby, /usr/bin/ruby -w, ruby3.4, jruby), minus files exclude matches.
    # Counts only `require "<literal>"` with no receiver, at ANY depth.
    "#paths":
      # each case writes lib/my_gem.rb with the given source; expected value is exact
      - 'require "json"'                      → ["json"]
      - 'require "json/add/core"'             → ["json/add/core"]
      - 'require "rake"'                      → ["rake"]
      - 'require "my_gem/version"'            → ["my_gem/version"]
      - 'require_relative "json"'             → []
      - 'name = "json"; require name'         → []
      - 'def load! = require("json")'         → ["json"]
      - 'require "json" if ENV["X"]'          → ["json"]
      - "begin\n  require \"socket\"\nrescue LoadError\nend" → ["socket"]
      - 'require "socket"' + 'require "json"' + 'require "io/console"' → ["io/console", "json", "socket"]  # sorted
      - json required from lib/my_gem.rb AND lib/my_gem/parser.rb → ["json"]  # once
      - socket required only from lib/my_gem/parser.rb → includes "socket"
      - lib/my_gem/types.rb is a directory → skipped, no crash
      - lib/my_gem/broken.rb with a syntax error on line 2
          → raises ParseError "lib/my_gem/broken.rb:2: unexpected local variable or method, expecting end-of-input"
      - lib/my_gem/tasks/release.rake requiring socket → includes "socket"
      - lib/my_gem/template.erb (not Ruby) → skipped, no crash
      - exclude: ["lib/my_gem/templates/**/*.rb"] with an ERB template there → skipped, no crash
      - exe/my_gem with "#!/usr/bin/env ruby\nrequire \"optparse\"" → ["optparse"]
      - the same with "#!/usr/bin/ruby -w", "#!/usr/bin/env ruby3.4", "#!/usr/bin/env jruby" → ["optparse"]
      - exe/my_gem that is a shell script (not valid Ruby) → []  # skipped, not parsed
      - exe/my_gem that is a binary (starts "\x7FELF") → []      # skipped, not parsed
      - exe/support/ directory beside exe/my_gem → ["optparse"]
      - spec/my_gem_spec.rb requiring json, nothing in lib/ → []
      - exclude: ["lib/my_gem/{templates,generators}/**/*.rb"] with socket required under both
          folders and json in lib/my_gem.rb → ["json"]   # brace globs
    "#to_s":
      # where it read, for StdlibSync's removal reason
      - no exclude globs → "lib/ or exe/"
      - exclude globs given → "lib/ or exe/ outside stdlib_exclude"

  Gempilot::StdlibSync:
    # new(collection, requires:, stdlib:).call → its changes (additions, then removals), applied;
    # then the collection saved, on every call. lib/my_gem.rb requires json unless a case says otherwise.
    "#call":
      - "gems: []" → ["Added json to rbs_collection.yaml"]; the file lists json
      - json and erb listed → ["Removed erb from rbs_collection.yaml: no Ruby file in lib/ or exe/ requires it"]
      - the same with exclude globs → "... no Ruby file in lib/ or exe/ outside stdlib_exclude requires it"
      - json and logger listed, lib requires both
          → ["Removed logger from rbs_collection.yaml: rbs no longer ships it as stdlib"]
      - json, {name: logger, ignore: true} and {name: erb, ignore: true} listed → file bytes unchanged
      - {name: json, ignore: false} listed → no changes   # a required library's entry with its own settings
      - json and steep listed → no changes                # steep is not stdlib
      - "# Keep this comment" then json listed → file bytes unchanged
      - json, erb and erb listed → the file lists only json, and one "Removed erb ..." line   # both copies go
      - json, steep and json listed → the file lists json, steep, and the only line is
          "Removed 1 repeated json entry from rbs_collection.yaml"
      - json, {json, ignore: true}, json, {json, ignore: true} listed → one plain json and both ignore
          entries stay; the only line is "Removed 1 repeated json entry from rbs_collection.yaml"
      - json, steep and steep listed → file bytes unchanged   # steep is not stdlib
      - json, a null name and name 123 listed → file bytes unchanged   # not plain, so never passed to RBSStdlib
      - erb and steep listed, lib requires socket, json and io/console
          → "Added io-console ...", "Added json ...", "Added socket ...", then "Removed erb ...";
            the file lists steep, io-console, json, socket in that order
      - the first call's save fails (the file is a directory) → the next call writes json
      - lib adds require "socket" after a first call → the next call adds socket   # each call reads requires afresh

  Gempilot::RBSCollection:
    # The gems: list as Entry values. Fixture: "# Keep this comment", path: .gem_rbs_collection,
    # gems: [{name: erb}, {name: tsort, ignore: true, source: {type: stdlib}}].
    "#each":
      - yields each entry and returns the collection; without a block, an Enumerator
    "#entries":
      - a copy: clearing it leaves names ["erb", "tsort"]
    "#add":
      - add("json") appends {name: json}, returns the collection, and leaves the file's bytes
    "#delete":
      - removes the given entry, finds an equal entry that is not first, and returns the collection
    "#delete_repeats":
      - json, erb, json, json listed → names ["json", "erb"]: the first listing stays; returns the collection
    "#save":
      - an unchanged list → file bytes unchanged
      - after deleting an entry the list does not hold → file bytes unchanged
      - returns the collection
      - after add("json") the file loads to {path: .gem_rbs_collection, gems: [{name: erb},
        {name: tsort, ignore: true, source: {type: stdlib}}, {name: json}]}, and its text is the
        fixture's, comment included, plus "  - name: json\n" after the tsort entry
    "#to_s": '"rbs_collection.yaml"'
    "#inspect": '"#<Gempilot::RBSCollection rbs_collection.yaml>"'
    a null gems: list, or none:
      - no entries

  Gempilot::RBSCollection::SettingsFile:
    # The file's settings, read the way rbs reads them; raises Invalid naming the file.
    "#gems":
      - "gems:\n  - name: erb\n" → [{"name" => "erb"}], its entries frozen
      - "gems:\n" and "path: .gem_rbs_collection\n" → []
      - "gems:\n  - name: erb\n    source: :stdlib\n" → the Symbol :stdlib
      - "? [a, b]\n: 1\ngems: []\n" → []   # a key that is not a string
      - "gems: [\n" → Psych::SyntaxError including "(rbs_collection.yaml)"
      - "", "--- null\n", "--- false\n" → the empty-file message, got nil / nil / false
      - "- name: json\n" → '<path>: the file must be a map of settings, got [{"name" => "json"}]'
      - "gems: []\n---\nfoo: 1\n" → "<path>: the file must hold one YAML document, got 2"
      - "gems:\n- name: steep\ngems:\n- name: erb\n" → '<path>: each setting must appear once, got ["gems"]'
      - "? [a, b]\n: 1\n? [a, b]\n: 2\ngems: []\n" → '<path>: each setting must appear once, got [["a", "b"]]'
      - "gems:\n  - name: erb\n    ignore: true\n    ignore: false\n" → '<path>: each setting must appear once, got ["ignore"]'
      - '"1": a' then '1: b' → no error: two settings, as rbs loads them
      - "base: &base []\ngems: *base\n" → '<path>: the file holds YAML that rbs does not load, got "Alias parsing…"'
      - "since: 2024-01-01\ngems: []\n" → '<path>: the file holds YAML that rbs does not load, got
          "Tried to load unspecified class: Date"'
      - "ratio: !!float abc\ngems: []\n" → '<path>: the file holds YAML that rbs does not load, got
          "invalid value for Float(): \"abc\""'
      - "gems: []\nx: !!str {a: 1}\n" → '<path>: the file holds YAML that rbs does not load, got …'
      - "gems: []\nx: !!omap [{a: 1}]\n" → '<path>: the file must not use ordered maps (!!omap), …: write a
          plain map instead, got
          ["tag:yaml.org,2002:omap"]'
      - an !omap list inside a gems entry → the same message, got ["!omap"]
      - "x: " then 2,000 nested lists → '<path>: the file holds YAML that rbs does not load, got
          "stack level too deep"'
      - "---\n---\ngems:\n- name: json\n" → "<path>: the file must hold one YAML document, got 2"
      - two merge keys (<<: {path: …} then <<: {sources: []}) → read, as rbs reads them
      - "gems:\n- name: steep\n<<: {gems: [{name: erb}]}\n" → '<path>: each setting must appear once, got ["gems"]'
      - "gems: json\n" → '<path>: "gems" must be a list of entries like "- name: json", got "json"'
      - "gems:\n  - json\n" → '<path>: each "gems" entry must be a map like "name: json", got "json"'
      - "\uFEFFgems: []\npath: .gem_rbs_collection\n" → '<path>: the file starts with a byte order mark, which
          makes rbs read only part of it: remove the mark, got "\uFEFF"'
      - "\uFEFF# Keep this comment\ngems: []\n" → read; a write keeps the mark
      - "\uFEFFgems: [\n…" → Psych::SyntaxError: the YAML would not parse without the mark either
    "#write":
      # write(gems:) on "# Keep this comment\npath: .gem_rbs_collection\ngems: []\n"
      - write(gems: [{name: json}]) → the file loads to {path: .gem_rbs_collection, gems: [{name: json}]}
        and reads "# Keep this comment\npath: .gem_rbs_collection\ngems:\n  - name: json\n"
      - "#gems" after a write is the list written
      - it keeps none of the objects it was given: changing the list afterwards does not reach "#gems"
      - it returns the file
      - it writes in place: the file's inode stays, a hard link shares the new content, a symlink stays
        and its target gets the new content, and a read-only file raises Errno::EACCES, after which
        "#gems" is still the list the file holds
      - "path: :collection" stays the Symbol :collection
      - with Ruby reading files as US-ASCII (the C locale): a UTF-8 file's "# Paquets réservés" is kept;
        a file in ISO-8859-1 raises Psych::SyntaxError naming the file, as rbs's read does; an entry
        outside ASCII written to a file all in ASCII is written in UTF-8
      - with Ruby reading files as ISO-8859-1: a file in ISO-8859-1 ("# Paquets réservés", "path:
        répertoire") is written back in ISO-8859-1, so rbs reads the same comment and setting; an entry
        "名", which no bytes give rbs there, gets the settings written whole with YAML.dump in UTF-8; a
        UTF-8 file whose bytes convert to C1 controls ("# Édité par rake rbs:stdlib") raises
        Psych::SyntaxError naming the file, as rbs's read does
      - with Ruby reading files as ISO-8859-7, a UTF-8 file read as UTF-8 only because "ή" doesn't
        convert stays readable by rbs once the edit drops that line: it is written in ISO-8859-7; when
        a kept comment has a character ISO-8859-7 lacks ("# café", with "path: Ρυθμίσεις"), the
        settings are written whole with YAML.dump in ISO-8859-7, which rbs reads
      - with Ruby reading files as Windows-1252, a file whose bytes are UTF-8 only by chance ("# prix:
        Â€", bytes C2 80) is read and written in Windows-1252
      - with Ruby also converting what it reads to UTF-8 (default_internal) under the C locale, the
        file's bytes are read as they are
    "#name": '"rbs_collection.yaml"'

  Gempilot::RBSCollection::SettingsText:
    # The text of the file and the settings rbs reads from it (the checks listed under SettingsFile
    # "#gems" run here). Built with the text and the filename its messages name.
    - "#gems" lists the entries; "gems: json\n" raises naming the filename it was given
    - "#with_gems" on "# Keep this comment\npath: .gem_rbs_collection\ngems:\n  - name: erb\n" with
      [erb, json] → that text plus "  - name: json\n"; its own text stays as it was
    - it is YAML.dump of the new settings when the edited text would repeat a setting a merge key gives
      ("<<: {gems: [{name: erb}]}"), would not parse ("{path: .gem_rbs_collection}"), or would
      change another setting (no gems:, and the file ends in "note: |\n  text" with no line break)
    - it is YAML.dump of the new settings, raising nothing, for an explicit gems key with its list on
      the value's line ("? gems\n: - name: erb\n") or ending the text without a value ("? gems\n")
    - it is YAML.dump of the new settings for an empty map with a tag ("!!map {}"), raising nothing
    - it is YAML.dump of the new settings when dropping an entry would change the blank lines a "|+"
      block scalar before it keeps
    - "#with_gems" on "gems: json\n" raises Invalid
    - "#rewritten_with_gems" is YAML.dump of the settings with the new list, without the comments
    - "#to_s" is the text

  Gempilot::RBSCollection::GemsEdit:
    # Text in, text out. Built with the text, its Outline, the list the text gives (from:) and the
    # new list (to:); "#to_s" is the edited text.
    - the file rbs collection init writes (no gems:), to [json, erb] → its text plus
      "gems:\n  - name: json\n  - name: erb\n"; to [] → its text plus "gems: []\n"
    - a block list with comments ("gems: # the list", comments above entries and after the list):
      adding json → "  - name: json\n" after the last entry, before the comment after the list;
      dropping erb → only its line goes; dropping rbs (ignore: true, a trailing comment) → both its lines
      go; json in place of the last → written where the last was; to [] → "gems: [] # the list", every
      comment kept
    - json, erb, json to [json, erb] → the later json line goes
    - "gems:\n- name: erb\n" (YAML.dump's column) → the new entry at column 0
    - entries over several lines (a nested map, a flow map closing on its own line, a |- block scalar)
      → every line of each dropped entry goes
    - "gems: [{name: erb}] # the list" to [erb, json] → "gems: # the list\n  - name: erb\n  - name: json\n";
      to [] → "gems: [] # the list"
    - "gems: # the list" (null) to [json] → "gems: # the list\n  - name: json\n"; to [] → "gems: [] # the list"
    - no newline at the end → one is added before the new entry
    - CRLF line endings → the added lines end in CRLF
    - "# Ünïcödé" before "gems: [{name: é}]" → columns count characters
    - NEL, LS and PS between comment lines, and CR line endings → lines counted as libyaml counts them;
      the added lines end in CR
    - a block scalar ending the text with no line break, the list before it → the text's end unchanged
    - no gems:, then "...\n# after the document\n" → the list goes before the "..." line
    - comments indented under entries (after a blank line, too): dropping the entry deletes them with
      it; an entry added after it goes below them
    - an entry whose dash stands alone ("-\n    name: erb") or carries only a comment ("- # cgi"):
      dropping it deletes the dash's line too; an added entry takes the dashes' column
    - a bracketed list over several lines with comments inside, one right after "[" → those comments,
      as lines two spaces in, above the block list it becomes; to [] → under "gems: [] # the list";
      with CR LF line endings, the comments come without their line breaks
    - comments within a bracketed list's entries ("{name: erb, # templates", "name: cgi # the CGI")
      → kept above the block list too
    - no final line break, json in place of the last entry → written where the last was, with no
      blank line before it
    - an entry whose last key has no value ("? ignore"), then a blank line and a column-0 comment:
      dropping it keeps the blank line and the comment
    - an entry whose last value is a list of one empty item: dropping it deletes the list's dash too
    - "gems: !!seq # the list" emptied → "gems: !!seq [] # the list"; "gems: &list # the list" emptied
      → "gems: &list [] # the list"
    - "gems: !!seq [{name: erb}] # the list": emptied → "gems: !!seq [] # the list"; to [erb, json] →
      "gems: !!seq # the list\n  - name: erb\n  - name: json\n"
    - "gems: # the list\n  [{name: erb}] # templates\n": to [erb, json] → "gems: # the list\n  # templates\n
      - name: erb\n  - name: json\n" (block lines two spaces in); emptied → "gems: # the list\n  []\n
      # templates\n"; such a list on the last line with no line break → no blank line before the block
    - a null list under a key indented three columns → the block list five columns in; a comment from
      inside a bracketed list there goes five columns in too
    - "gems: !!null # the list": to [json] → "gems: # the list\n  - name: json\n" (no list carries a
      null's tag); emptied → "gems: [] # the list"
    - "gems:\n  null # nothing yet\n": to [json] → "gems:\n  # nothing yet\n  - name: json\n"; emptied →
      "gems:\n  []\n  # nothing yet\n"; the same with "!!null # nothing yet" there; "gems:\n  &none\n"
      to [json] → "gems:\n  - name: json\n"
    - "gems: &list # stdlib the gem requires\n  # add entries below\n  ~\n" to [json] → both comments,
      two spaces in, above "  - name: json"
    - settings indented one column and no gems: → " gems:\n   - name: json\n" after them; the same
      after a byte order mark before the only setting, which libyaml counts as a column; with an
      explicit "? path" key first, "gems:" goes at column 0, the column of its question mark, also
      under a tag on the map ("--- !!map\n? path\n: …")

  Gempilot::RBSCollection::FileText:
    # A file's bytes and the UTF-8 text they hold, read as rbs reads them; built with the bytes and
    # the locale's encoding. #encode gives bytes rbs reads as the new text, or nil.
    - UTF-8 bytes under a UTF-8 locale → read as UTF-8; a new text comes back as its UTF-8 bytes
    - ISO-8859-1 bytes under an ISO-8859-1 locale → read in it; a new text goes back in ISO-8859-1;
      one holding a character ISO-8859-1 lacks ("名") → nil, as rbs would read it from no bytes
    - UTF-8 bytes under ISO-8859-1 ("# Gergő") → converted from ISO-8859-1, as rbs reads them
    - UTF-8 bytes under ISO-8859-7 that don't convert ("ή") → read as UTF-8; a new text without them
      → in ISO-8859-7, which rbs reads as it
    - Windows-1252 bytes that UTF-8 would read as a C1 control (C2 80) → read in Windows-1252
    - Windows-31J's 87 90 ("≒", which converts back as 81 E0) before and after an edit → kept as 87 90
    - Big5-HKSCS bytes ("# 我哋嘅設定", "# 啲咗啲咗定定"), where Ruby's characters and its converter's
      split differently → the new text in Big5-HKSCS throughout, as the kept bytes would decode to
      another text, or not decode at all
    - ISO-8859-7 bytes that are UTF-8 by chance once the edit drops the rest → still written in
      ISO-8859-7, as rbs reads them
    - a Big5-HKSCS "／" stored as A2 41, which converts back as A1 FE, in what changes → the new text in
      UTF-8, which doesn't convert from Big5-HKSCS, so rbs reads it as UTF-8
    - Windows-1252 bytes that are UTF-8 holding U+FFFE, which YAML refuses (EF BF BE) → read in
      Windows-1252
    - ISO-8859-1 bytes under a US-ASCII locale → taken as UTF-8, as rbs takes them, for YAML to refuse

  Gempilot::RBSCollection::TextLines:
    # A text's lines as libyaml splits them, so a mark's line and column give an offset.
    - "a\nb\r\nc\rd" NEL "e" LS "f" PS "g" → to_a ["a", "b", "c", "d", "e", "f", "g"]
    - "# note\r\ngems: []\n": [] and each give lines without their breaks; size 2; offset(1, 6) is the
      index of "[]"; offset(2, 0) and offset(3, 2) the text's length; newline "\r\n"; ends_with_break? true
    - newline is "\r" with lone CRs and "\n" with no break; ends_with_break? is false without a final
      break and true after a final LS
    - each returns the lines; without a block, an Enumerator; [] past the last line is ""

  Gempilot::RBSCollection::Outline:
    - "gems: []\n---\nfoo: 1\n" → document_count 2; "gems: []\n...\n" → 1
    # repeated_keys { |yaml| load(yaml) }: each key of each map in the first document, loaded by the block
    - "gems:\n- name: steep\ngems:\n- name: erb\n" → ["gems"]
    - a list key given twice → [["a", "b"]]; a key repeated inside a gems entry → ["ignore"]
    - "'gems': []\ngems: []\n" → ["gems"]; '"1": a' then '1: b' → []
    - two merge keys with maps in one map → []; "<<: 1\n<<: 2\n" (not a merge) → ["<<"]
    - a merged map (or list of maps) giving a key the map or another merge gives → that key; a merged
      map that itself merges a key, a binary key decoding to <<, and a merged list holding an ordered
      map count too; a symbol key spelled <<, !!str <<, << holding [1], or << holding a non-empty
      !!omap counts as a plain key; << holding an empty !!omap merges nothing
    - ordered_map_tags: !!omap and the local !omap on a list, at any depth (also inside a gems entry)
      → their tags; a string tagged !!omap, or none → []
    - find_setting(name): the key and value nodes of the top-level key that loads as name, so a !!binary
      key decoding to "gems" counts; a !ruby/symbol gems key, a key only in a nested map or brought in
      by a merge key, a top-level list ("- gems\n- []\n"), or no documents → nil
    - settings_column: 0 at the margin, 2 for settings indented two, 1 after a byte order mark
      (libyaml counts it), 0 for an explicit "? path" key first (its question mark's column), the
      settings' column under a tag or anchor on the map's own line ("!!map\n  path: …" → 2; with an
      explicit key first, "--- !!map\n? path…" → 0, its question mark's column), nil for a top-level
      list or no documents
    - built without a block that loads YAML → ArgumentError
    - a top-level list of distinct maps, no documents → []
    - "gems: [\n" → Psych::SyntaxError naming the file

  Gempilot::RBSCollection::Entry:
    # A Data value: its settings are a deep-frozen copy, and entries with equal settings are equal.
    - .named("json") → settings {"name" => "json"}, plain
    - plain? is false with ignore: true, ignore: false, version:, source:, a null name, or name 123
    - named("erb") == new({"name" => "erb"})
    - its settings are frozen all the way down; the hash it was given stays unfrozen

  Gempilot::RBSCollection::Addition, Removal and Deduplication:
    # Commands, equal only to themselves. Fixtures: gems [erb], [erb, json] and [json, erb, json].
    - Addition.new(collection, "json").apply → names ["erb", "json"];
      to_s "Added json to rbs_collection.yaml"
    - Removal.new(collection, the json entry, "nothing requires it").apply → names ["erb"];
      to_s "Removed json from rbs_collection.yaml: nothing requires it"
    - Deduplication.new(collection, the first json entry).apply → names ["json", "erb"];
      to_s "Removed 1 repeated json entry from rbs_collection.yaml", before and after apply;
      with json listed three times, "Removed 2 repeated json entries from rbs_collection.yaml"
    - none equals another change built from the same parts

integration_specs:
  # Harness: rbs_task_spec's own around hook gives each example a fresh tmpdir as Pathname.pwd,
  # an unbundled env and a fresh Rake.application. Each example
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
      - keeps every line init wrote, comments included: the file is init's text plus
        "gems:\n  - name: json\n"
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
    invalid file (also unit-tested in spec/gempilot/rbs_collection/settings_file_spec.rb):
      - "gems: json"     → raises RBSCollection::Invalid naming the file and "json"
      - "gems:\n  - json" → raises RBSCollection::Invalid naming the file and "json"
      - "- name: json"   → raises RBSCollection::Invalid naming the file
    rbs:default_gems is not defined

    with an existing list:
      # gems: [{name: json}, {name: erb}, {name: io-console},
      #        {name: tsort, ignore: true}, {name: steep}]
      # lib requires json, io/console and socket
      - keeps "json" exactly once
      - keeps "io-console"                       # regression: was deleted every run
      - removes "erb"                            # plain, stdlib library, not required
      - prints "Added socket ..." then "Removed erb from rbs_collection.yaml: no Ruby file in lib/ or exe/ requires it"
      - keeps {name: tsort, ignore: true} unchanged   # entry has its own settings
      - keeps "steep"                            # not a stdlib library
      - preserves the order of kept entries; added names go after them
    existing list where the required gem carries settings:
      # gems: [{name: json, ignore: true}]; lib requires json
      - keeps {name: json, ignore: true} and does not add a second json
    existing list naming the required gem twice:
      # gems: [{name: json}, {name: json}]; lib requires json
      - gem_names == ["json"]
      - prints "Removed 1 repeated json entry from rbs_collection.yaml"
    rbs_collection.yaml whose "gems:" is null:
      - writes gems: [{name: json}]
    rbs_collection.yaml that is empty:
      - raises RBSCollection::Invalid "<path>: the file is empty: restore it, or delete it so rbs
        collection init writes a fresh one, got nil"
    stdlib_exclude: ["lib/my_gem/templates/**/*.rb"], with an ERB template there requiring socket:
      - does not raise; gem_names == ["json"]
      - with socket listed, prints "Added json to rbs_collection.yaml" then "Removed socket from
        rbs_collection.yaml: no Ruby file in lib/ or exe/ outside stdlib_exclude requires it"
    stdlib_exclude: "lib/my_gem/templates/**/*.rb" (one String), with the same template:
      - does not raise; gem_names == ["json"]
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
  - RBSTask class RDoc says rake setup adds the stdlib the gem requires and removes plain entries for
    stdlib nothing requires or rbs has retired (logger, even when the gem requires it), that entries
    for other gems or with a key besides name stay, shows stdlib_exclude:, and shows a real rake setup run
  - the RDoc examples of RBSCollection, SettingsFile, SettingsText, GemsEdit, TextLines, FileText, Outline, Entry,
    Addition, Removal, GemRequires and RBSStdlib run as written; Addition's and Removal's build their
    collection, apply, save and print their line
  - rake desc for rbs:setup: "Sync rbs_collection.yaml with the stdlib the gem requires, then install the collection"
  - GemRequires RDoc example is real: a lib/my_gem.rb requiring "io/console" and "json"
    and its actual output ["io/console", "json"]
  - rake desc for rbs:stdlib: "Sync rbs_collection.yaml with the stdlib the gem's code requires"

cleanup:
  - delete Rubygems::Env, its sig, and its spec (nothing calls it)
  - sig/ updated for RBSStdlib, GemRequires, StdlibSync, RBSCollection
    (with the _Change interface) and its SettingsFile, SettingsText, GemsEdit, TextLines, FileText, Outline,
    Entry, Addition and Removal
  - sig/ names nothing outside rbs core and the stdlib sig/manifest.yaml declares (pathname,
    outside core before rbs 4); other gems' types (Prism's and Psych's nodes) are untyped. So a gem
    that bundles gempilot can validate its own signatures with rbs 3 or 4, whatever signatures its
    bundle has for prism. spec/signatures_spec.rb runs `rbs --no-collection -r gempilot validate`
    under the bundle's rbs and under rbs ~> 3.9.0 (a bundle built in tmp/rbs3); without the
    manifest the rbs 3 run fails on Pathname.

# Out of scope
#   - requires computed at runtime, autoload, Kernel.require with a receiver
#   - stdlib needed only by spec/, test/ or sig/: such an entry is removed unless it has a
#     key besides name (the documented way to keep it)
#   - an exe/ script without a shebang (not recognized as Ruby; use a ruby shebang)
#   - prefix over-match: require "net/http/persistent" adds net-http
```
