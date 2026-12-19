require "json"
require "digest"
def collect(path)
  files = JSON.parse(File.read(path)).fetch("files")
  sites = Hash.new { |h,k| h[k]=[] }
  files.select { |f| f["kind"]=="ruby" }.each do |f|
    f.fetch("calls").each do |c|
      next unless c["kind"]
      key = [f.fetch("path"),*c.values_at("start","end","node","method_name")]
      sites[key] << c.values_at("kind","return_type","method_decls")
    end
  end
  diagnostics = files.flat_map { |f| Array(f["diagnostics"]).map { |d| [f["path"],d] } }
  [sites,diagnostics]
end
def known(rows)
  rows.count { |kind,type,_| kind=="typed" && type && !%w[untyped bot].include?(type) }
end
def delta(a,b)
  freq = b.tally
  a.reject { |k| (freq[k]=freq.fetch(k,0)-1)>=0 }
end
root,*names = ARGV
reports = names.map { |name| "#{root}/#{name}.json" }
data = reports.each_cons(2).map do |before,after|
  a,x = collect(before)
  b,y = collect(after)
  raise unless a.transform_values(&:size)==b.transform_values(&:size)
  changed = a.keys.filter_map do |key|
    next if a[key].tally==b[key].tally
    {key:,before:a[key],after:b[key],gain:known(b[key])-known(a[key])}
  end
  added = delta(y,x)
  removed = delta(x,y)
  gains = changed.sum { |row| [row[:gain],0].max }
  losses = changed.sum { |row| [-row[:gain],0].max }
  puts [File.basename(after),gains,losses,added.size,removed.size].join(" ")
  {before:,after:,changed:,added:,removed:,pins:[before,after].map { |p| Digest::SHA256.file(p).hexdigest }}
end
File.write("#{root}/compare124.json",JSON.pretty_generate(data))
