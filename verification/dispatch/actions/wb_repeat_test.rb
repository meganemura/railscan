require "json"
base,both,neither,*singles=ARGV
def delta(base,path)
  Dir.glob("**/*.rbs",base:base).select { |f| File.binread(base+"/"+f)!=File.binread(path+"/"+f) }.sort
end
expected=["account.rbs","oauth/authorization_code.rbs"]
raise unless delta(base,both)==expected && delta(base,neither).empty?
raise unless singles.map { |dir| delta(base,dir) }==expected.reverse.map { |f| [f] }
# Break stability of two reads while preserving the first guard.
[true,false].repeated_permutation(2) do |stable,halt|
  value=Object.new
  read=-> { value }
  intervening=-> { value=nil unless stable }
  reached=[]
  if read.call
    intervening.call
    reached << read.call
  end
  raise unless reached.include?(nil)==!stable
  rendered=read.call.nil?
  action=[]
  action << read.call unless rendered && halt
  raise unless action.include?(nil)==(!stable && !halt)
end
