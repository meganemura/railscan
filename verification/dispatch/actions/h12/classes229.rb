require "digest"
require "json"
load File.join(__dir__, "slice225.rb")
root=ARGV.fetch(0)
held=ENV.fetch("HOLD","").split(",")
hosts=%w[Comment Hat Message ModMail Story]
files=Dir["#{root}/app/**/*.rb"].sort.to_h{|f| [f.delete_prefix("#{root}/"),File.read(f)]}
abort unless Digest::SHA256.hexdigest(files.fetch("app/models/short_id.rb"))=="ee84955c6c8cb0496c3ec1b8328a8f12d59bc1aff57afd05b2ea61c1d1ce22bb"
entries={}
files.each do |file,src|
  src.lines.each_with_index do |s,i|
    next unless s.include?("ShortId")
    next if file=="app/models/short_id.rb"
    abort unless s.strip=="self.short_id = ShortId.new(self.class).generate"
    host=src[/^class (\w+) </,1]
    abort unless hosts.include?(host) && !entries.key?(host)
    entries[host]=[file,i+1,s.strip,Digest::SHA256.hexdigest(src)]
  end
end
abort unless entries.keys.sort==hosts
require_relative "constructor230"
sites=Constructor230.scan(root,"verify227").fetch("ShortId")
abort unless sites.size==entries.size
types=sites.map do |site|
  abort if site[:reason]
  ctor,host=site[:facts]
  name=host.fetch("return_type")[/singleton\(::(\w+)\)/,1]
  abort unless ctor["method_decls"]==["::ShortId.new"] && host["method_decls"]==["::#{name}#class"]
  abort unless entries.fetch(name).values_at(0,1,3)==site.values_at(:path,:line,:sha)
  host.fetch("return_type")
end.sort
abort unless types.uniq.size==entries.size
types=types.join(" | ")
types="(#{types})"
rows=[]
{"short_id"=>{"klass"=>types,"generation_attempts"=>"::Integer"},
 "short_id/candidate_id"=>{"klass"=>types,"id"=>"::String","to_s"=>"::String"},
 "hat"=>{"assign_short_id"=>"::String"}, "message"=>{"assign_short_id"=>"::String"},
 "mod_mail"=>{"assign_short_id"=>"::String"}}.each do |file,fields|
  rbs=File.read("tmp/pre229-#{File.basename(file)}.rbs")
  fields.each do |field,type|
    deps=%w[lookup_epoch normal_construction]
    deps+=case field
    when "klass" then %w[closed_entries no_class_rebind exact_hosts standard_class constant_epoch]
    when "generation_attempts" then %w[counter_writers integer_successor]
    when "assign_short_id" then ["generate_contract",file]
    else %w[id_writers random_string]
    end
    names=case field
    when "klass" then %w[klass klass= initialize]
    when "generation_attempts","id" then [field,field+"="]
    else [field]
    end
    names.each do |name|
      original=rbs.lines.grep(/^  def #{Regexp.escape(name)}: /)
      abort name unless original.one?
      old=original.first
      new=old.sub("untyped klass",type+" klass").sub("(untyped)","(#{type})").sub(/ -> untyped$/, " -> #{type}")
      abort name if new==old
      active=!held.intersect?(deps)
      rows<<{file:,name:,old:,new:,deps:,active:}
      rbs.sub!(old,new) if active
    end
  end
  File.write("#{root}/sig/sigfactory/#{file}.rbs",rbs)
end
File.write("#{root}/classes229-proof.json",JSON.pretty_generate({entries:,sites:,rows:}))
