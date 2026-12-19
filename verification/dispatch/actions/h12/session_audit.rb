require "json"
require "digest"
def inventory(file)
  rows={}
  diag=[]
  JSON.parse(File.read(file))["files"].each do |f|
    Array(f["diagnostics"]).each{|d|diag<<[f["path"],d]}
    Array(f["calls"]).each do |c|
      next unless c["kind"]
      key=[f["path"],*c.values_at("start","end","method_name","node")]
      (rows[key]||=[])<<c
    end
  end
  [rows,diag]
end
a,x=inventory(ARGV.fetch(0))
b,y=inventory(ARGV.fetch(1))
raise unless a.transform_values(&:length)==b.transform_values(&:length)
old=x-y
fresh=y-x
raise unless old.size==1 && fresh.size==1
file,d=old.first
raise unless file=="app/controllers/settings_controller.rb" && d["start"]["line"]==202 && d["call"]["arguments"]==[{"node"=>"send","type"=>"untyped"}]
d["call"]["arguments"].first["type"]="(::String | nil)"
raise unless x.tally==y.tally
changes=a.keys.select{|k|a[k]!=b[k]}
raise unless changes.all?{|k|k.first.end_with?("/settings_controller.rb","/login_controller.rb","/authenticatable.rb")}
reads=changes.select{|k|%w[[] delete].include?(k[3])}
raise unless reads.size==27
reads.each do |k|
  owners=%w[::ActionDispatch::Request::Session ::Rack::Session::Abstract::SessionHash].map{|o|"#{o}##{k[3]}"}
  raise unless [a,b].all?{|h|h[k].one? && h[k].first["method_decls"]==owners}
end
p reads.map{|k|b[k].first["return_type"]}.tally
