require "json"
ARGV.each do |path|
  rows=JSON.parse(File.read(path))
  heads=rows.map{|r| r.fetch("head")}
  raise unless heads.uniq==heads
  losses=heads.map do |cut|
    live=[]
    rows.each do |r|
      raise unless r.fetch("needs").all?{|n| heads.index(n)<heads.index(r["head"])}
      live << r["head"] if r["head"]!=cut && (r["needs"]-live).empty?
    end
    gone=[cut]
    loop do
      more=rows.select{|r| r["needs"].intersect?(gone)}.map{|r| r["head"]}-gone
      break if more.empty?
      gone.concat(more)
    end
    raise unless heads-live==heads.intersection(gone)
    gone.size
  end
  p [path,rows.size,losses.tally]
end
