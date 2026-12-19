require "set"
require_relative "hosts295"
data=JSON.parse(File.read(ARGV.fetch(1)))
files=$LOADED_FEATURES.to_set
def project(data,files)
  data["rows"].filter_map do |r|
    next if r["reason"]=="shadowed"
    guards=[]
    blockers=[]
    r["writes"].each do |m,file,line,status|
      next unless %w[unknown conflict].include?(status)
      if status=="unknown" && !files.include?(file)
        guards<<file
      else
        blockers<<[file,line]
      end
    end
    fact=r.fetch("fact")
    type="() -> ::#{fact.fetch("target")}"
    RBS::Parser.parse_method_type(type)
    r.merge("absent"=>guards.uniq,"blocked"=>blockers,"fragment"=>blockers.empty? ? type : nil)
  end
end
snapshot=project(data,files)
active=->(rows){rows.select{|r|r["fragment"]}.map{|r|[r["host"],r["fact"]["name"]]}}
keys=active.call(snapshot)
raise unless keys.uniq==keys && keys.include?(["RBS::Prototype::Runtime","builder"])
changes=snapshot.flat_map{|r|r["absent"]}.uniq.to_h do |file|
  removed=keys-active.call(project(data,files|[file]))
  raise unless removed==active.call(snapshot.select{|r|r["absent"].include?(file)})
  [file,removed]
end
raise unless active.call(project(data,files|changes.keys)).size==data["rows"].count{|r|r["reason"]=="conditional"}
obj=RBS::Prototype::Runtime.allocate
obj.instance_variable_set(:@env,RBS::Environment.new)
raise unless obj.builder.instance_of?(RBS::DefinitionBuilder) && obj.builder.equal?(obj.builder)
raise unless obj.method(:untyped).owner==RBS::Prototype::Runtime::Helpers
obj.instance_variable_set(:@builder,:other)
raise unless obj.builder==:other
File.write(ARGV.fetch(2),JSON.pretty_generate({pins:data["pins"],snapshot:,changes:}))
p [keys.size,changes.transform_keys{|f|File.basename(f)}]
