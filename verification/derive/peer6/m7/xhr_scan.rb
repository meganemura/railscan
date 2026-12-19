require "json"
require "digest"
require "prism"
require "ripper"

NAMES=%w[request request= set_request! @_request xhr? xml_http_request?].freeze
DYNAMIC=%w[send public_send __send__ eval class_eval module_eval instance_eval instance_exec
  class_exec module_exec define_method define_singleton_method remove_method undef_method
  alias_method instance_variable_set remove_instance_variable prepend].freeze

def scan(source)
  offsets=[0]
  source.lines.each{|line|offsets<<offsets.last+line.bytesize}
  lex=Ripper.lex(source).filter_map do |(line,col),kind,name,_|
    next unless %i[on_ident on_ivar].include?(kind) && NAMES.include?(name)
    [offsets.fetch(line-1)+col,name]
  end
  tree=Prism.parse(source)
  raise unless tree.success?
  reads=[]
  dynamic=[]
  queue=[tree.value]
  until queue.empty?
    n=queue.pop
    queue.concat(n.compact_child_nodes)
    next unless Prism::CallNode===n
    name=n.name.to_s
    if DYNAMIC.include?(name)
      dynamic<<[n.location.start_offset,name]
    elsif %w[request xhr?].include?(name) && !n.arguments && !n.block
      reads<<[n.message_loc.start_offset,name]
    end
  end
  {lex:lex.sort,reads:reads.sort,dynamic:dynamic.sort}
end

dir=ARGV.fetch(0)
raw=File.read("#{dir}/lobsters.json")
raise unless Digest::SHA256.hexdigest(raw)=="e0b7b4a30828285fe1e9d426348e2ffc129ea44497ef2b2538fb00a57b2f8aa4"
reports=JSON.parse(raw).map do |path,sha,_|
  source=File.read("verification/targets/lobsters/"+path)
  raise path unless Digest::SHA256.hexdigest(source)==sha
  r=scan(source)
  raise [path,r].inspect unless r[:lex]==r[:reads]
  {path:,sha:,**r}
end
bad=["self.request = replacement","@_request ||= replacement","set_request!(value)",
     "def request; nil; end","def xhr?; nil; end","alias xhr? other","undef xhr?",
     "def xml_http_request?; nil; end","self.request += value"]
bad.each do |text|
  r=scan(text)
  raise text if r[:lex]==r[:reads]
end
%w[send public_send instance_variable_set].each{|op|raise if scan("#{op}(:request, x)")[:dynamic].empty?}
p reports.flat_map{|r|r[:dynamic].map(&:last)}.tally
p reports.flat_map{|r|r[:reads].map(&:last)}.tally
File.write("#{dir}/xhr_scan.json",JSON.generate(reports))
