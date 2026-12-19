path="lib/sigfactory/workspace.rb"
s=File.read("on/"+path)
s.sub!("        checked.each do |path|\n          Outline.aliases", "        conflicts = Set.new\n        checked.each do |path|\n          Outline.aliases") or raise
s.sub!(".each { |owner, name, singleton, copied| aliases[[owner, name, singleton]] = copied }",<<~'CODE'.strip.gsub("\n","\n          ")) or raise
.each do |owner, name, singleton, copied|
  key = [owner, name, singleton]
  conflicts << key if aliases.key?(key) && aliases[key] != copied
  aliases[key] = copied
end
CODE
s.sub!("      in_blocks = checked.flat_map", "      conflicts.each { |key| aliases.delete(key) } if ENV[\"SIGFACTORY_OVERRIDES_ALIASES\"] == \"1\"\n      in_blocks = checked.flat_map") or raise
File.write("fixed/"+path,s)
