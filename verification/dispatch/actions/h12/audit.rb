require "json"
require "digest"
def read_report(path)
  files=JSON.parse(File.read(path)).fetch("files")
  ruby=files.select{|f|f["kind"]=="ruby"}
  sites={}
  ruby.each do |f|
    f.fetch("calls").each do |c|
      next unless c["kind"]
      key=[f["path"],c["start"],c["end"],c["method_name"],c["node"]]
      (sites[key]||=[])<<[c["kind"],c["return_type"],c["method_decls"]]
    end
  end
  totals=ruby.map{|f|f.fetch("stats")}.reduce{|a,b|a.merge(b){|_,x,y|x+y}}
  count=totals.values.sum
  raise unless count==sites.values.sum(&:size)
  diag=files.flat_map{|f|Array(f["diagnostics"]).map{|d|[f["path"],d]}}
  concrete=sites.transform_values{|entries|entries.count{|kind,type,_|kind=="typed" && type && !%w[bot untyped].include?(type)}}
  p [ruby.size,count,totals,concrete.values.sum,diag.size]
  [sites,diag,concrete]
end
base,trial,out=ARGV
a,d,x=read_report(base)
b,e,y=read_report(trial)
raise "changed call inventory" unless a.transform_values(&:size)==b.transform_values(&:size)
raise "diagnostics changed" unless d.tally==e.tally
changes=x.keys.filter_map do |key|
  next if x[key]==y[key]
  {site:key,before:a[key],after:b[key],delta:y[key]-x[key]}
end
p changes.group_by{|r|r[:site][3]}.transform_values{|rows|rows.sum{|r|r[:delta]}}
File.write(out,JSON.pretty_generate({pins:[base,trial].map{|p|Digest::SHA256.file(p).hexdigest},changes:}))
