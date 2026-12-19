require "rbs"
require "digest"
require "json"
base,out=ARGV
pin=Digest::SHA256.file("#{out}/app/models/stats.rb").hexdigest
raise unless pin=="b4d0d4e2ad340ce6ac4d61480aa7fbfd1f9b1f31b742d0a17f5b79ab0401dcd9"
held=ENV.fetch("HOLD","").split(",")
rows=[]
%w[stats active_support/time_with_zone].each do |stem|
  sig=File.readlines("#{base}/#{stem}.rbs").map do |line|
    next line unless line =~ /^  def (?:self\.)?(fill_\w+_graph_cache|cache_monthly_graph|get_cached_graph|strftime): .* -> untyped$/
    name=$1
    deps=%w[stable_dispatch]
    case name
    when "strftime"
      deps+=%w[standard_time_conversion]
      type="::String"
    when "get_cached_graph"
      deps+=%w[closed_cache_keys standard_html_safe cached_svg_string]
      type="::String"
    else
      deps+=%w[cache_write_contract normal_yield cache_monthly_graph]
      type="bool?"
    end
    active=(held & (deps+[name])).empty?
    rows<<{stem:,name:,deps:,active:,type:}
    active ? line.sub(/untyped$/,type) : line
  end.join
  RBS::Parser.parse_signature(sig)
  File.write("#{out}/sig/sigfactory/#{stem}.rbs",sig)
end
File.write("#{out}/stats-proof.json",JSON.pretty_generate({pin:,rows:,held:,verified:false}))
p rows.size
