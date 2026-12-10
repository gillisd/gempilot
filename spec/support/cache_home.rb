## A cache directory for this test run, removed when it exits. rbs clones its collection
## under $XDG_CACHE_HOME/rbs; a cache per run keeps concurrent runs from colliding on the
## clone's git lock.
##
##   Gempilot::Shell.run("bundle", "exec", "rbs", "collection", "install", env: CacheHome.env)
module CacheHome
  DIR = Dir.mktmpdir("gempilot_spec_cache")
  at_exit { FileUtils.remove_entry(DIR) }

  def self.env = { "XDG_CACHE_HOME" => DIR }
end
