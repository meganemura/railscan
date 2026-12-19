require "json"
audit,dir,out=ARGV
raise if File.exist?(out)
missing=JSON.parse(File.read(audit)).fetch("edges").select{|e|e.last=="unresolved"}
groups=missing.group_by{|row|row[2]}
entries=groups.map do |target,edges|
  owner,name=target.split(".",2)
  raise unless edges.all?{|r|r[3].nil? && r[4] && r[0].start_with?(owner+"::ActiveRecord_")}
  kind=case target
  when /^::ActiveStorage::/ then :framework
  when /^::User\.find_by_password_reset_token!?$/ then :secure_password
  when /^::(Edit|Leaf)\.leafable_types$/ then :delegated_type
  when /^::(Access\.levels|Account\.outside_apps|Book\.themes|Edit\.actions|Leaf\.statuses|User\.roles)$/ then :enum
  else :unknown
  end
  file=owner.delete_prefix("::").gsub("::","/").gsub(/([a-z])([A-Z])/,'\1_\2').downcase+".rbs"
  lines=File.readlines(dir+"/"+file).grep(/^  def self\.#{Regexp.escape(name)}: /)
  {target:,kind:,receivers:edges.map(&:first),direct:lines,forward:edges.map{|e|e[4]}}
end
File.write(out,JSON.pretty_generate(entries))
p entries.group_by{|e|e[:kind]}.transform_values{|a|[a.size,a.sum{|e|e[:receivers].size},a.count{|e|e[:direct].one?}]}
