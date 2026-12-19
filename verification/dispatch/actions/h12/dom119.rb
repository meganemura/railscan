require "digest"
require "json"
root = ARGV.fetch(0)
file = "app/jobs/send_webmention_job.rb"
src = File.read("#{root}/#{file}")
pin = Digest::SHA256.hexdigest(src)
raise unless pin=="f675058effe98d095d62c02559e6b0a7cf56061618e473470aaa2269ed284194"
held = ENV.fetch("HOLD","").split(",")
dom = File.read("tmp/pre-dom119/nokogiri.rbs")
job = File.read("tmp/pre-dom119/send_webmention_job.rbs")
dom.sub!("  class Document\n","  class Document\n    def css: (::String) -> ::Nokogiri::XML::NodeSet\n") or raise
dom.sub!("  class Node\n",<<~RBS) or raise
  class NodeSet
    def css: (::String) -> ::Nokogiri::XML::NodeSet
    def empty?: () -> bool
    def attribute: (::String) -> ::Nokogiri::XML::Attr?
  end
  class Node
RBS
dom.sub!("  class Attr < Node\n","  class Attr < Node\n    def value: () -> ::String\n") or raise
rows = []
deps = %w[stable_dom standard_css same_selector ordinary_attribute]
edges = []
src.lines.each_cons(2).with_index do |(a,b),i|
  query = a[/!(doc\.css\(.*\)\.css\("\[href\]"\))\.empty\?$/,1]
  next unless query
  read = query+'.attribute("href")'
  raise unless b.strip == read+".value"
  offset = src.lines.take(i+1).join.bytesize + b.byteindex(read)
  edges << {query:,read:,offset:,deps:}
  rows << "#{offset}\t#{read}\tnonnull:::Nokogiri::XML::NodeSet" unless held.intersect?(deps)
end
raise unless edges.size==3
rules = {
 "endpoint_from_body"=>["::String html","::String?",%w[closed_helpers standard_css ordinary_attribute]],
 "endpoint_from_headers"=>["::String? header","::String?",%w[closed_helpers string_header standard_match]],
 "perform"=>["::Story story","::Net::HTTPSuccess?",%w[closed_queue standard_gid standard_dispatch finite_fetch]],
 "send_webmention"=>[nil,"::Net::HTTPSuccess?",%w[finite_fetch standard_dispatch]]
}
rules.each do |name,(args,type,needs)|
  next if held.intersect?(needs)
  job.sub!(/^  def #{name}: .*$/) do |line|
    line.sub!(/\(untyped \w+\)/,"(#{args})") if args
    line.sub!(/ -> untyped$/, " -> #{type}") or raise
    line
  end or raise
end
File.write("#{root}/sig/sigfactory/nokogiri.rbs",dom)
File.write("#{root}/sig/sigfactory/send_webmention_job.rbs",job)
File.write("#{root}/dom119-proof.json",JSON.pretty_generate({file:,pin:,edges:,held:,rules:}))
File.write("#{root}/dom.tsv",[file,*rows].join("\n")+"\n\n"+src)
File.write("#{root}/predom.tsv",File.read("tmp/pre-dom119.tsv"))
ARGV.replace([root,"predom","dom"])
load File.join(__dir__,"merge_sites.rb")
