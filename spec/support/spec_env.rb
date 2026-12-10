## Environment for the commands a test run starts. Each run gets its own cache directory,
## because rbs clones its collection under $XDG_CACHE_HOME/rbs and concurrent runs collided
## on the clone's git lock. Git runs no background maintenance, which could still be writing
## to a test's repository while the test deletes it.
##
##   Gempilot::Shell.run("git", "commit", "-m", "Initial commit", env: SpecEnv::VARS)
module SpecEnv
  CACHE_HOME = Dir.mktmpdir("gempilot_spec_cache")
  at_exit { FileUtils.remove_entry(CACHE_HOME) }

  VARS = {
    "XDG_CACHE_HOME" => CACHE_HOME,
    "GIT_CONFIG_COUNT" => "1",
    "GIT_CONFIG_KEY_0" => "maintenance.auto",
    "GIT_CONFIG_VALUE_0" => "false",
  }.freeze
end
