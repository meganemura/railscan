# frozen_string_literal: true

require_relative "diagnostic_delta"
pos = {"line"=>1,"column"=>2}
d = ["app/a.rb",pos,"Ruby::NoMethod","unknown"]
call = ["app/a.rb",pos,pos,"run",["::A#run"],"::Integer"]
base = {"checker"=>"test","sources"=>{"a"=>"same"},"libs"=>[],"calls"=>[call],"diagnostics"=>[d,d]}
changed = base.merge("calls"=>[call.first(4) + [[], "untyped"]],"diagnostics"=>[d])
delta = RailsFacts::DiagnosticDelta.compare(base,changed)
raise unless delta[:counts].values_at(:removed,:added,:changed_concrete,:lost_declaration) == [1,0,1,1]
raise unless RailsFacts::DiagnosticDelta.compare(changed,base)[:counts][:gain] == 1
begin
  RailsFacts::DiagnosticDelta.compare(base,base.merge("sources"=>{}))
  raise "mismatched source accepted"
rescue RuntimeError => e
  raise unless e.message == "different sources"
end
