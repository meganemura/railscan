require "prism"
require "set"
require "json"
root=ENV.fetch("DATA","/workspace/ruby-semantics/tmp")
File.open("risks.tsv","w") do |out|
  out.puts %w[app pattern sites defs typed_slots].join("\t")
  %w[lb wb].each do |app|
    slots=File.readlines(root+"/"+(app=="lb" ? "tables/s5.tsv" : "base943.tsv"),chomp:true).drop(1).map { _1.split("\t") }.reject { %w[untyped -].include?(_1[4]) }.group_by { [_1[0].delete_prefix("::"),_1[1],_1[2]] }
    defs=JSON.parse(File.read("#{root}/kw2/#{app}/rows.json")).group_by { [_1["file"],_1["line"],_1["name"]] }
    hits=Hash.new { |h,k| h[k]=[0,Set.new,Set.new] }
    visit=lambda do |n,file,owner,formats|
      if Prism::DefNode===n
        owner=[file,n.location.start_line,n.name.to_s]
        formats=false
      end
      hit=lambda do |name|
        z=hits[name]
        z[0]+=1
        next unless owner
        z[1]<<owner
        defs.fetch(owner,[]).each do |r|
          slots.fetch([r["owner"].to_s.delete_prefix("::"),r["singleton"].to_s,r["name"]],[]).each { |s| z[2]<<s.take(4) }
        end
      end
      if Prism::CallNode===n
        formats=true if n.name==:respond_to && n.block
        hit.call("format_safe_writer") if formats && n.safe_navigation? && n.attribute_write?
        hit.call("format_halt") if formats && !n.receiver && [:fail,:raise].include?(n.name)
        hit.call("bare_fail") if !n.receiver && n.name==:fail
        hit.call("keyword_spread_only") if n.arguments&.arguments&.any? { |v| Prism::KeywordHashNode===v && v.elements.all? { Prism::AssocSplatNode===_1 } }
        hit.call("literal_nil_block") if Prism::BlockArgumentNode===n.block && Prism::NilNode===n.block.expression
        hit.call("rollback_literal") if n.name==:raise && n.arguments&.arguments&.first&.slice&.end_with?("Rollback")
        hit.call("group_in_scope") if n.name==:scope && (n.block || n.arguments) && n.slice.match?(/\bgroup\b/)
      elsif Prism::DefNode===n
        hit.call("override_#{n.name}") if %i[fail raise head render render_to_body _extract_redirect_to_status].include?(n.name)
      elsif Prism::ReturnNode===n
        arg=n.arguments&.arguments&.first
        hit.call("early_response") if Prism::CallNode===arg && !arg.receiver && %i[head redirect_to redirect_back fail raise].include?(arg.name)
      end
      n.compact_child_nodes.each { visit.call(_1,file,owner,formats) }
    end
    Dir["#{root}/#{app}/app/**/*.rb"].sort.each { |path| visit.call(Prism.parse_file(path).value,path.delete_prefix("#{root}/#{app}/"),nil,false) }
    %w[format_safe_writer format_halt bare_fail keyword_spread_only literal_nil_block rollback_literal group_in_scope override_fail override_raise override_head override_render override_render_to_body override__extract_redirect_to_status early_response].each do |k|
      n,d,t=hits[k]
      out.puts [app,k,n,d.size,t.size].join("\t")
    end
  end
end
