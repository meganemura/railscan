# Full raw diagnostic deltas. T-number pairs are annotated, never discarded.
require_relative "call_alignment"

module ViewProbeAudit
  module_function
  def load_pair(root,paths)
    tables = paths.map { JSON.parse(File.read(_1)) }
    files = tables.map { _1.fetch("files") }
    diagnostics = files.map { |rows| rows.flat_map { |f| f.fetch("diagnostics").map { [f.fetch("path"),_1] } }.tally }
    sources = JSON.parse(File.read(File.join(root,"sources.json")))
    calls = files.map do |rows|
      ruby = rows.select { _1["kind"]=="ruby" }
      raise unless ruby.size==sources.size && ruby.all? { _1["status"]=="typed" }
      ruby.to_h { [_1.fetch("path"),_1.fetch("calls")] }
    end
    pairs = {}
    unmatched = []
    sources.each do |path,sha|
      src = File.read(File.join(root,path))
      raise path unless Digest::SHA256.hexdigest(src)==sha
      matched,left,right = CallAlignment.align(src,*calls.map { _1.fetch(path) })
      unmatched << [path,left,right] unless left.empty? && right.empty?
      matched.each do |span,x,y|
        key = [path,*span]
        raise if pairs.key?(key)
        pairs[key] = [x,y].map { _1.values_at("kind","method_decls","return_type") }
      end
    end
    [pairs,unmatched,diagnostics,tables.last["failed"]]
  end

  def difference(old,now)
    delta = (old.keys|now.keys).filter_map do |key|
      count = now.fetch(key,0)-old.fetch(key,0)
      [*key,count] unless count.zero?
    end
    groups = delta.select { |_,d,_| d["code"]=="Ruby::BlockTypeMismatch" && d["message"]&.scan(/T\(\d+\)/)&.one? }
      .group_by { |path,d,_| [path,d.merge("message"=>d["message"].sub(/T\(\d+\)/,"T(*)"))] }
    annotated = groups.values.select { |g| g.size==2 && g.map(&:last).sort==[-1,1] }
    {raw:delta,number_only:annotated}
  end

  def compare(before,after)
    old,u1,d1,f1 = before
    now,u2,d2,f2 = after
    raise "positions changed" unless old.keys.sort==now.keys.sort
    changes = Hash.new { |h,k| h[k]=[] }
    old.each do |key,a|
      b = now.fetch(key)
      next if a==b
      type = if a.all? { _1.last=="untyped" } && b.uniq.one? && b.all? { |kind,decl,t| kind=="typed" && decl&.any? && t && !t.include?("untyped") }
        :result
      elsif a.all? { _1.first=="untyped" } && b.uniq.one? && b.first.first=="typed" && b.first.last=="untyped"
        :dispatch
      else
        :review
      end
      changes[type] << [key,a,b]
    end
    {count:old.size,changes:,unmatched_before:u1,unmatched_after:u2,diagnostics:d1.zip(d2).map { difference(*_1) },failed:[f1,f2]}
  end
end

if $PROGRAM_NAME==__FILE__
  root,s1,t1,s2,t2,out = ARGV
  report = ViewProbeAudit.compare(*[[s1,t1],[s2,t2]].map { ViewProbeAudit.load_pair(root,_1) })
  File.write(out,JSON.pretty_generate(report))
  p [report[:count],report[:changes].transform_values(&:size),report[:unmatched_before]==report[:unmatched_after],
     report[:diagnostics].map { [_1[:raw].size,_1[:number_only].size] },report[:failed].map(&:size)]
end
