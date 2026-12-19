require "json"
require "digest"
root = ARGV.fetch(0)
dir = "#{root}/sig/sigfactory"
runs = JSON.parse(File.read("#{root}/contracts.json"))
full = runs.fetch("redirect_to+head")
files = Dir.glob("**/*.rbs",base:dir).to_h { [_1,File.read("#{dir}/#{_1}")] }
apis = {"head"=>["head","true"],"redirect_to"=>["instrumentation","::Integer"]}
apis.each do |name,(file,type)|
  files.fetch("action_controller/#{file}.rbs").sub!(/^(  def #{name}: .* -> )untyped$/,'\1'+type)
end
full["edits"].each_value { |f,old,line| raise unless files.fetch(f).sub!(old,line) }
hashes = ->(tree) { tree.transform_values { Digest::SHA256.hexdigest(_1) } }
raise unless hashes.call(files) == full["hashes"]
runs.except("redirect_to+head").each do |enabled,clean|
  copy = files.transform_values(&:dup)
  (apis.keys-[enabled]).each do |name|
    f = "action_controller/#{apis.fetch(name).first}.rbs"
    copy[f] = File.read("#{dir}/#{f}")
  end
  lost = enabled.empty? ? full["edits"].keys : clean.fetch("lost")
  full["edits"].slice(*lost).each_value { |f,old,line| raise unless copy.fetch(f).sub!(line,old) }
  raise unless hashes.call(copy) == clean["hashes"]
  raise unless full["rounds"].last["diag"] == clean["rounds"].last["diag"]
  p [enabled,copy.size,clean["edits"].size]
end
