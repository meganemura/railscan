require "json"
base,out,held,system_out,system_held=ARGV
raise unless system("diff","-qr",base,held) && system("diff","-qr",out,system_held)
proof=JSON.parse(File.read(out+".json"))
raise unless proof["refresh"].size==10 && proof["sites"].one?
%w[loaded stable refresh].each do |dep|
  proof["rules"].each do |file,name,old,new_type,deps|
    lines=File.readlines(out+"-"+dep+"/oauth/"+file+".rbs")
    raise unless lines.any?{|l|l.include?("def #{name}:") && l.include?(deps.include?(dep) ? old : new_type)}
  end
end
%w[capy web matcher].each do |dep|
  path=system_out+"-"+dep+"/system_test_helper.rbs"
  JSON.parse(File.read(system_out+".json"))["rules"].each do |name,(_,result,deps)|
    row=File.readlines(path).find{|l|l.include?("def #{name}:")}
    raise unless row.end_with?("} -> "+(deps.include?(dep) ? "untyped" : result)+"\n")
  end
end
# A non-null stored column says nothing about later in-memory assignments.
klass=Struct.new(:field)
loaded=klass.new("ok")
other=loaded
other.field=nil
raise unless loaded.field.nil? && klass.new.field.nil?
