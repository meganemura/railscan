# frozen_string_literal: true
require "json"
dir = ARGV.fetch(0)
def read(dir,mode,stage)
  JSON.parse(File.read("#{dir}/#{mode}-#{stage}.json"))
end
results = %w[scarp steep].map do |mode|
  base,merged = read(dir,mode,"merge")
  start,rebinding,guard = read(dir,mode,"guard")
  original,guarded,final = read(dir,mode,"routes")
  raise unless [base,merged,guard].zip([original,start,guarded]).all? { |a,b| a["calls"].tally == b["calls"].tally }
  stages = [base,merged,rebinding,guard,final]
  stages.each do |r|
    raise unless r["entries"].tally == base["entries"].tally && r["lost"].empty?
    raise unless r["calls"].size == 314
    inspect_call = r["calls"].select { |(path,pos,_,name),_| path.end_with?("/typed_id.rb") && pos["line"] == 37 && name == "inspect" }
    raise unless inspect_call.one? && inspect_call.first.drop(1) == ["typed",["::Kernel#inspect"]]
  end
  bad,fixed = read(dir,mode,"probe")
  notes = fixed["entries"] - bad["entries"]
  raise unless notes.size == 3 && notes.map { _1[/check_unsaved.rb:(\d+)/,1] }.sort == %w[1 2 3]
  raise unless (bad["entries"] - fixed["entries"]).empty?
  p [mode,stages.map { |r| r["calls"].count { _1[1] == "typed" } },final["entries"].size,notes.size]
  stages.map { _1["added"].tally }
end
raise unless results.first == results.last
