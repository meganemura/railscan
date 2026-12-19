require "json"
require "prism"
require "digest"
out=ARGV.fetch(0)
held=ENV.fetch("HOLD","").split(",")
redirect=File.read("tmp/pre-mime.rbs")
if (held & %w[redirect_back_or_to redirect_to stable_lookup]).empty?
  raise unless redirect.sub!(/^(  def redirect_back_or_to: .* -> )untyped$/){$1+"::Integer"}
end
File.write("#{out}/sig/sigfactory/action_controller/redirecting.rbs",redirect)
rows=[]
records=[]
owner="::ActionController::MimeResponds"
report="#{out}/lifeall.json"
JSON.parse(File.read(report))["files"].each do |f|
  path=f["path"]
  next unless path.start_with?("app/controllers/") && path.end_with?(".rb")
  source=File.read("#{out}/#{path}")
  lines=[]
  calls=f.fetch("calls")
  matches=lambda do |n,decl,type|
    hits=calls.select{|c|c["start"]["line"]==n.message_loc.start_line && c["method_name"]==n.name.to_s}
    hits.one? && hits.first["kind"]=="typed" && hits.first["method_decls"]==[decl] && (!type || hits.first["return_type"]==type)
  end
  Prism.parse(source).value.breadth_first_search do |n|
    if Prism::CallNode===n && n.name==:respond_to && Prism::BlockNode===n.block
      needs=%w[ordinary_negotiation fixed_handlers no_variants stable_lookup]
      exits={}
      reason=catch(:hold) do
        throw :hold,"form" unless !n.receiver && !n.arguments && n.block.parameters&.slice=="|format|" && matches.call(n,"#{owner}#respond_to","untyped")
        n.block.body.body.each do |arm|
          throw :hold,"registration" unless Prism::CallNode===arm && arm.receiver&.slice=="format" && !arm.arguments && %i[html json rss any].include?(arm.name) && !exits.key?(arm.name) && matches.call(arm,"#{owner}::Collector##{arm.name}",nil)
          unless arm.block
            exits[arm.name]="nil"
            next
          end
          throw :hold,"variant" unless Prism::BlockNode===arm.block && !arm.block.parameters
          arm.block.body.breadth_first_search do |x|
            throw :hold,"control" if [Prism::BreakNode,Prism::NextNode,Prism::RedoNode,Prism::ReturnNode].any?{|k|k===x}
            false
          end
          last=arm.block.body.body.last
          if Prism::IfNode===last && Prism::ElseNode===last.subsequent
            ends=[last.statements,last.subsequent.statements].map{|seq|seq.body.last}
            throw :hold,"if" unless ends.all?{|e|Prism::CallNode===e && e.name==:render && !e.receiver && !e.block && matches.call(e,"::ActionController::Instrumentation#render","::String")}
            needs<<"render"
            exits[arm.name]="String"
            next
          end
          throw :hold,"tail" unless Prism::CallNode===last && !last.receiver && !last.block
          if last.name==:redirect_back_or_to && matches.call(last,"::ActionController::Redirecting#redirect_back_or_to","untyped")
            needs.concat(%w[redirect_back_or_to redirect_to])
            exits[arm.name]="Integer"
            next
          end
          tag={render:"String",redirect_to:"Integer"}[last.name]
          throw :hold,last.name.to_s unless tag && matches.call(last,"::ActionController::Instrumentation##{last.name}","::#{tag}")
          needs<<last.name.to_s
          exits[arm.name]=tag
        end
        nil
      end
      offset=n.location.start_offset
      active=!reason && (held & needs).empty? && !exits.empty?
      lines<<[offset,"respond_to","mime:"+exits.values.uniq.sort.join(",")].join("\t") if active
      rows<<{path:,offset:,pin:Digest::SHA256.hexdigest(source),line:n.location.start_line,needs:needs.uniq,exits:,reason:,active:,verified:false}
    end
    false
  end
  records<<[path,*lines].join("\n")+"\n\n"+source unless lines.empty?
end
raise unless rows.size==37
File.write("#{out}/mime.tsv",records.join("\0"))
File.write("#{out}/mime-flow.json",JSON.pretty_generate({base:Digest::SHA256.file(report).hexdigest,held:,rows:}))
p rows.map{|r|r[:reason]}.tally
