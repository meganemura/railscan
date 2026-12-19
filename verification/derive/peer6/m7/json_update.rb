require "json"
require "digest"
require "fileutils"
require "open3"
app,life,out=ARGV
model=File.expand_path("#{app}/app/models/oauth/error.rb")
raise unless Digest::SHA256.file(model).hexdigest=="3f5015c9fba16c0ec54f6fd8f0f7858126a6fdf85d4f5c1c1ae84cd0e6b86072"
raise unless Digest::SHA256.file("#{life}/calls.json").hexdigest=="7ad02dbfe5cade333ce08f69ebb9690864eb4af72c960d6af64fdae869bbdef9"
module Oauth; end
require model
inputs=JSON.load_file("#{life}/calls.json")
Dir.mkdir(out)
proof=File.read("#{__dir__}/JsonUpdate.lean")
proof<<"\nopen JsonUpdate JsonLife\n"
observed=[]
# key, value, Lean literal for that value. Newest writes come last here.
d=["description","changed",'.str "changed"']
n=["description",nil,".null"]
f=["description",false,".bool false"]
c=["code",:other,'.sym "other"']
u=["unrelated",false,".bool false"]
writes=[[],[u],[d],[n],[f],[f,d],[c],[c,n]]
seen={}
inputs.fetch("calls").each do |id,kind,path,sha,line,expr|
  code=inputs.fetch("sites").key(id)
  raise unless code.match?(/\A[a-z_]+\z/)
  args=kind=="default" ? [] : ["sample"]
  writes.each_with_index do |ops,i|
    error=Oauth::Error.public_send(code,*args)
    alias_ref=error
    ops.each{|key,val,_|alias_ref.instance_variable_set("@"+key,val)}
    result=error.as_json(Object.new,nil)
    raise unless result==error.as_json
    text=result.fetch(:error)
    present=result.key?(:error_description)
    general=String===text && (!present || String===result[:error_description])
    modes=[general && present && text==code,general && present,general]
    observed<<[path,line,id,i,modes]
    key=[id,i]
    if seen.key?(key)
      raise unless seen[key]==modes
      next
    end
    seen[key]=modes
    ws=ops.reverse.map{|field,_,v|"(#{field.to_json},#{v})"}.join(",")
    proof<<%Q{#eval [some "#{code}",none,none].zip [true,true,false] |>.map fun p => verify ⟨p.1,p.2⟩ fields (init fields [] "#{code}" "sample") [#{ws}] []\n}
  end
end
File.write("#{out}/observations.json",JSON.generate(observed))
File.write("#{out}/Check.lean",proof)
log,ok=Open3.capture2e({"LEAN_PATH"=>File.expand_path(life)},"lean","#{out}/Check.lean")
raise log.lines.first(12).join unless ok.success? && !log.include?("sorryAx")
checks=log.lines.grep(/^\[/).map{|l|JSON.parse(l)}
raise unless checks==seen.values
p [observed.size,checks.size,checks.transpose.map{|xs|xs.count(true)}]

# Timing control only. This deliberately violates the Symbol invariant.
def conversion_control(field,value)
  error=Oauth::Error.new(:old,"value")
  converter=Object.new
  converter.define_singleton_method(:to_s) do
    error.instance_variable_set(field,value)
    "old"
  end
  error.instance_variable_set(:@code,converter)
  [error.as_json,error.code,error.description]
end
record,code,_=conversion_control(:@code,:reset)
raise unless record.fetch(:error)=="old" && code==:reset
record,_,desc=conversion_control(:@description,false)
raise unless record.fetch(:error_description)==false && desc==false
