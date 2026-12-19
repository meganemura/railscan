require "json"
require "prism"
require "rbs"
require "digest"
root,rails,out,*paths=ARGV
raise unless Digest::SHA256.file(rails).hexdigest=="a8fa11e47ba93f809bffdd2eb6bde6711ff89a8ca8d372f4c90d73fd6b9a902c"
raise unless paths.size==2
reports=paths.map{|p|JSON.parse(File.read(p)).fetch("files").select{|f|f["kind"]=="ruby"}.to_h{|f|[f["path"],f.fetch("calls")]}}
owner=["::ActionController::MimeResponds#respond_to"]
def pos(loc,side)
  {"line"=>loc.public_send("#{side}_line"),"column"=>loc.public_send("#{side}_column")}
end
def terminals(node)
  if Prism::IfNode===node
    raise unless Prism::ElseNode===node.subsequent
    return [node.statements,node.subsequent.statements].flat_map{|s|terminals(s.body.last)}
  end
  raise unless Prism::CallNode===node && !node.receiver && !node.block
  [node]
end
def sites(report,owner)
  report.flat_map{|file,rows|rows.filter_map{|r|[file,r["start"]] if r["method_decls"]==owner && r["node"]=="block"}}
end
keys=reports.map{|r|sites(r,owner)}
raise unless keys.first.size==18 && keys.first.tally==keys.last.tally
hold=ENV.fetch("HOLD","").split(",")
results=keys.first.map do |file,start|
  text=File.read(File.join(root,file))
  tree=Prism.parse(text)
  raise unless tree.success?
  entry=tree.value.breadth_first_search{|n|Prism::CallNode===n && n.name==:respond_to && pos(n.location,:start)==start}
  raise unless !entry.receiver && !entry.arguments && entry.block.parameters.slice=="|format|"
  reports.each_with_index do |report,i|
    finish=pos(i.zero? ? entry.message_loc : entry.location,:end)
    raise unless report.fetch(file).one?{|r|r.values_at("start","end","kind","method_decls","return_type")==[start,finish,"typed",owner,"untyped"]}
  end
  branches=entry.block.body.body.map do |call|
    raise unless Prism::CallNode===call && call.receiver.slice=="format" && !call.arguments
    raise unless %i[html json md turbo_stream].include?(call.name)
    facts=if call.block
      raise if call.block.parameters || call.block.breadth_first_search{|n|%i[break_node return_node yield_node].include?(n.type)}
      terminals(call.block.body.body.last).map do |tail|
        raise unless %i[head redirect_to render render_errors].include?(tail.name)
        found=reports.map do |r|
          site=r.fetch(file).select{|c|c.values_at("start","end","method_name")==[pos(tail.location,:start),pos(tail.location,:end),tail.name.to_s]}
          raise [file,tail.location.start_line].inspect unless site.one?
          site.first.values_at("kind","method_decls","return_type")
        end
        kind,decls,type=found.first
        raise found.inspect unless found.uniq.one? && kind=="typed" && decls.one? && !type.match?(/untyped|void|bot/)
        [tail.location.start_line,decls.first,type]
      end
    else
      [[call.location.start_line,"empty_variant","nil"]]
    end
    [call.name.to_s,facts]
  end
  raise unless branches.map(&:first).uniq.size==branches.size
  deps=["collector"]+branches.map(&:first)+branches.flat_map{|_,facts|facts.map{|f|f[1]}}
  type=branches.flat_map{|_,facts|facts.map(&:last)}.uniq.join(" | ")
  RBS::Parser.parse_type(type,require_eof:true)
  {file:,sha:Digest::SHA256.hexdigest(text),start:,branches:,deps:,normal:hold.intersect?(deps) ? nil : type}
end
File.write(out,JSON.pretty_generate({results:,pins:paths.map{|p|Digest::SHA256.file(p).hexdigest},
 requires:["standard collector and registered MIME identities","no variant overrides, external registration or control escape",
 "only negotiated arm invoked","terminal declarations hold for every nested receiver"],verified:false,rename:false}))
p results.map{|r|r[:normal]}.tally
