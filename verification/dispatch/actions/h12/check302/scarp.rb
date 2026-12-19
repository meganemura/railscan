module Scarp
  def self.executable = ENV.fetch("SCARP_EXECUTABLE")
  def self.command_env = {"SCARP_RBS_DIR"=>Gem.loaded_specs.fetch("rbs").full_gem_path}
end
