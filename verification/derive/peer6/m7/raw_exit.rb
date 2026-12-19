require_relative "nullable_projection"
prior,out=ARGV
ledger=JSON.parse(pin("#{prior}/db.json","8791ed5df3cd53559c077899ca7062a1b46e383d135b3eb5824b7958a9d00c87"),symbolize_names:true)
types={"int"=>"::Integer","str"=>"::String","flag"=>"bool","zone"=>"::ActiveSupport::TimeWithZone","time"=>"::Time","sym"=>"::Symbol","float"=>"::Float"}
rows=ledger.map do |r|
  row={owner:r[:owner],name:r[:name].sub(/_for_database$/,"_before_type_cast"),db:r[:name],codec:r[:codec]}
  next row.merge(hold:"open JSON input") if r[:adapter]=="json"
  sqlite={"integer"=>%w[int],"text"=>%w[str],"date"=>%w[str],"real"=>%w[float int],"boolean"=>%w[int]}[r[:codec]]
  writes=r[:fact].fetch(:writes).split(" | ").map do |type|
    case type
    when /^"/ then "str"
    when /^:[^:]/ then "sym"
    else types.invert.fetch(type)
    end
  end
  # Form scalars, nil, and canonical generated writer inputs. Excludes arbitrary objects.
  writes=(writes+%w[str]).uniq
  atoms=(sqlite+writes+r[:read].map{|t|types.invert.fetch(t)}).uniq
  ts=atoms.map{|a|types.fetch(a)}
  row.merge(sqlite:,writes:,result:ts.one? ? "#{ts.first}?" : "(#{ts.join(" | ")})?")
end
Dir.mkdir(out)
FileUtils.cp_r("#{prior}/.",out)
todo=rows.reject{|r|r[:hold]}
check(out,todo,true)
check(out,todo,false)
proof=File.read("#{__dir__}/RawExit.lean")+"\nopen RawExit\n"
def atoms(tags)
  "["+(tags+["null"]).map{|t|".#{t}"}.join(", ")+"]"
end
todo.each_with_index do |r,i|
  profile="(⟨.#{r[:codec]},#{atoms(r[:sqlite])},#{atoms(r[:writes])}⟩ : Profile)"
  decoded=atoms(r.fetch(:read).map{|t|types.invert.fetch(t)})
  proof<<"theorem covers#{i} : bound #{profile} ⊆ #{decoded} := by decide\n"
  proof<<"example : #{decoded} ⊆ bound #{profile} := by decide\n"
end
FileUtils.cp("#{__dir__}/DbExit.lean",out)
File.write("#{out}/ReadRaw.lean",proof)
Dir.chdir(out) do
  abort unless system("lean","-o","DbExit.olean","DbExit.lean")
  abort unless system({"LEAN_PATH"=>Dir.pwd},"lean","ReadRaw.lean")
end
File.write("#{out}/raw.json",JSON.generate(rows))
p rows.group_by{|r|r[:result]}.transform_values(&:size)
