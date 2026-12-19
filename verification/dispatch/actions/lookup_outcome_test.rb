require_relative "lookup_outcome"
require "json"
require "nokogiri"
raise unless Nokogiri::VERSION=="1.19.7"
class LookupProbe
  def read(d)
    d.at_css("link").attributes["href"].text
  end
  def via(d)
    read(d)
  rescue
    :handled
  end
end
probe=LookupProbe.new
paths={missing_node:"",missing_attr:"<link>",value:"<link href='ok'>"}
observed=paths.to_h do |path,src|
  d=Nokogiri::HTML(src)
  obs=begin
    [probe.read(d).class.name,nil]
  rescue NoMethodError=>e
    raise unless e.receiver.nil?
    [e.class.name,e.name]
  end
  raise unless probe.via(d)==(path==:value ? "ok" : :handled)
  [path,obs]
end
claims=[:dispatch,:nil_missing,:text,:local,:caller,:closed]
count=0
(0..claims.size).each do |size|
  claims.combination(size) do |proof|
    paths.each_key do |path|
      r=LookupOutcome.classify(path,proof)
      count+=1
      next if r[:result]=="unknown" && !proof.include?(:dispatch)
      held=path==:value ? :text : :nil_missing
      if !proof.include?(held)
        raise unless r[:result]=="unknown"
      else
        raise unless [r[:result],r[:at]]==observed[path]
        if path!=:value && !proof.include?(:local) && !proof.include?(:closed)
          raise unless r[:handler]=="unknown"
        end
      end
    end
  end
end
rows=JSON.parse(File.read(ARGV.first))["rows"]
p [count,rows.map{|r|LookupOutcome.classify(:missing_node,r["via"] ? claims-[:local,:closed] : claims)[:handler]}.tally]
