require_relative "wb_cache_guard"
out,*paths=ARGV
raise unless paths.size==6
before,after=paths.take(4).each_slice(2).with_index.map do |pair,i|
  groups=pair.map do |p|
    d=JSON.parse(File.read(p))
    %w[missing added held drift errors_removed].each{|k|raise unless d.fetch(k).empty?}
    errors=d.fetch("errors_added")
    raise unless errors.sum(&:last)==1-i
    errors.each do |(file,diag),_|
      raise unless file==CacheGuard::FILE && diag.dig("start","line")==130 &&
        diag["code"]=="Ruby::NoMethod" && diag["message"].include?("admin?")
    end
    d.fetch("gains").sort_by(&:to_s)
  end
  raise unless groups.first==groups.last
  groups.first
end
raise unless before.size==9 && after.size==10 && (before-after).empty? && (after-before).first.last=="admin?"
results=paths.last(2).map do |p|
  JSON.parse(File.read(p)).fetch("files").flat_map do |file|
    file.fetch("calls",[]).filter_map do |r|
      k=[file["path"],*r.values_at("start","end","method_name")]
      next unless after.include?(k)
      raise unless r["kind"]=="typed"
      if k.last=="admin?"
        raise unless r["receiver_type"]=="::Oauth::AccessToken" && r["return_type"]=="bool"
      elsif k.last==CacheGuard::NAME
        raise unless r["return_type"]=="(::Oauth::AccessToken | nil)"
      end
      [k,r["method_decls"],r["return_type"]]
    end
  end.sort_by(&:to_s)
end
raise unless results.first==results.last && results.first.size==10
File.write(out,JSON.generate({rows:results.first,verified:false,rename:false}))
