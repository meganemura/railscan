require "rbs"
require "json"
require "digest"
out=ARGV.fetch(0)
def members(path)
  rows=RBS::Parser.parse_signature(File.read(path)).last.flat_map do |d|
    d.members.map do |m|
      raise unless m.kind==:instance && m.overloads.one? && !m.visibility
      [[d.name.to_s,m.name.to_s],m.overloads.first.method_type.to_s]
    end
  end
  raise unless rows.to_h.size==rows.size
  rows.to_h
end
base=members("#{out}/normal.rbs")
closed=members("#{out}/closed.rbs")
raise unless base.size==10 && closed.size==16 && closed.slice(*base.keys)==base
raise unless File.binread("#{out}/open.rbs")==File.binread("#{out}/normal.rbs")
slot=JSON.load_file("#{out}/slots.json")
expected={["::Comment","previewing"]=>"true | nil",["::Story","previewing"]=>"true | nil",
  ["::ShortId","klass"]=>slot.fetch(846),["::ShortId::CandidateId","klass"]=>slot.fetch(850),
  ["::ShortId","generation_attempts"]=>"::Integer",["::ShortId::CandidateId","id"]=>slot.fetch(853)}
expected.each do |k,ty|
  raise unless closed.fetch(k)==RBS::Parser.parse_method_type("() -> (#{ty})").to_s
end
raise unless expected.keys.sort==(closed.keys-base.keys).sort
p [base.size,closed.size,Digest::SHA256.file("#{out}/closed.rbs").hexdigest]
