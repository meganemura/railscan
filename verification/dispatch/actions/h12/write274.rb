require "json"
require "prism"
require_relative "inputs238"
root=ARGV.fetch(0)
sources,_,_,pins=Inputs238.read(root,"verify230")
held=ENV.fetch("HOLD","").split(",")
reports=%w[entry256 wide271].map{|report|JSON.parse(File.read("#{root}/#{report}.json")).fetch("files")}
contracts={
  "::Time.current"=>["(::Time | ::ActiveSupport::TimeWithZone)",%w[time_current time_zone]],
  "::ActionController::Parameters#except"=>["::ActionController::Parameters",%w[parameters_except story_params]]
}
proof=[]
sources.each do |path,src|
  next unless src.match?(/Time\.current|\.except\(/)
  Prism.parse(src).value.breadth_first_search do |d|
    next false unless Prism::DefNode===d && !d.receiver && !d.parameters && Prism::StatementsNode===d.body
    tail=d.body.body.last
    next false unless Prism::CallNode===tail && tail.attribute_write? && !tail.safe_navigation? &&
      !tail.block && tail.arguments&.arguments&.one?
    rhs=tail.arguments.arguments.first
    next false unless Prism::CallNode===rhs && !rhs.block && !rhs.safe_navigation?
    next false if d.body.breadth_first_search{|n|%i[return_node rescue_node ensure_node block_node lambda_node].include?(n.type)}
    facts=reports.map do |files|
      file=files.find{|f|f["path"]==path}
      [tail,rhs].map do |n|
        loc=n.location
        found=file.fetch("calls").select{|c|c["method_name"]==n.name.to_s && c["start"].values_at("line","column")==[loc.start_line,loc.start_column] && c["end"].values_at("line","column")==[loc.end_line,loc.end_column]}
        found.one? ? found.first.slice("kind","method_decls","receiver_type","return_type","start","end") : nil
      end
    end
    right=facts.first.last
    next false unless right && right==facts.last.last && right["kind"]=="typed" && right["method_decls"]&.one?
    type,deps=contracts[right["method_decls"].first]
    next false unless type && type==right["return_type"]
    needs=deps+%w[closed_rhs_dispatch ordinary_control stable_constants]
    proof<<{path:,line:d.location.start_line,method:d.name.to_s,syntax:tail.slice,rhs:rhs.slice,needs:,type:,active:!needs.intersect?(held),facts:}
    false
  end
end
p proof.map{|r|r.values_at(:path,:method,:active)}
raise unless proof.size==2
{"story"=>["story","assign_initial_attributes"],"mod"=>["mod/stories_controller","update_story_attributes"]}.each do |base,(target,name)|
  item=proof.find{|r|r[:method]==name}
  file=File.read("tmp/pre274-#{base}.rbs")
  matches=file.lines.grep(/def #{name}: /)
  raise unless matches.one?
  updated=matches.first.sub(/\} -> .*$/,"} -> #{item[:active] ? item[:type] : 'untyped'}")
  file.sub!(matches.first,updated)
  File.write("#{root}/sig/sigfactory/#{target}.rbs",file)
end
File.write("#{root}/write274-proof.json",JSON.pretty_generate({pins:,proof:}))
