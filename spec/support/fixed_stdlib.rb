# A stdlib with a fixed list of libraries, standing in for Gempilot::RBSStdlib so a spec does
# not depend on which libraries the bundle's rbs ships or has retired.
class FixedStdlib
  def initialize(libraries:, retired: [])
    @libraries = libraries
    @retired = retired
  end

  def include?(name)
    libraries.include?(name) && !retired?(name)
  end

  def retired?(name)
    retired.include?(name)
  end

  def resolve(path)
    [path.tr("/", "-"), path.split("/").first].find { include?(it) }
  end

  private

  attr_reader :libraries, :retired
end
