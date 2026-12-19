require "prism"
require "json"
require_relative "inputs238"

# One sufficient support per path, all feasible paths required.
module Finder259
  module_function
  def bounds(host,model,paths,held)
    common=["standard_primary_key","standard_find_by","standard_find","no_local_escape","ordinary_control","exact_host_lookup","stable_lexical_scope",host]
    effects=%w[admin preload params lookup find instantiate preload_associations]
    misses=model=="Comment" ? %w[story_id id current_vote= vote_summary= current_reply=] : %w[id current_vote=]
    arms=paths.map do |label,premises|
      effects_for_path=effects.map{|op|"#{label}/preserves_truth/#{op}"}
      supports=[[label+"/scalar"]]+misses.map{|op|effects_for_path+["Array/missing/"+op,"standard_missing"]}
      witnesses=supports.map{|s|(s-premises) | (s & held)}
      {label:,premises:,supports:,missing:witnesses,excludes_array:witnesses.any?(&:empty?)}
    end
    open=common & held
    result=if open.any? || arms.empty?
      "untyped"
    elsif arms.all?{|a|a[:excludes_array]}
      "::#{model}?"
    else
      "(::#{model} | ::Array[::#{model}] | nil)"
    end
    {host:,model:,common:,open:,arms:,result:,verified:false}
  end
end

if $0==__FILE__
  root=ARGV.fetch(0)
  sources,_,_,pins=Inputs238.read(root,"verify230")
  held=ENV.fetch("HOLD","").split(",")
  rows=[]
  sources.each do |path,src|
    next unless path.start_with?("app/controllers/")
    model=if path=="app/controllers/comments_controller.rb"
      "Comment"
    elsif src.match?(/^  include StoryFinder$/)
      "Story"
    else
      next
    end
    host=src[/^class (\S+)/,1]
    origin=model=="Story" ? "app/controllers/concerns/story_finder.rb" : path
    name="find_"+model.downcase
    method=Prism.parse(sources.fetch(origin)).value.breadth_first_search{|n| Prism::DefNode===n && n.name.to_s==name}
    first,fallback,guard,last=method.body.body
    call=fallback.statements.body.first.value
    abort unless first.value.name==:find_by && fallback.predicate.slice=="@user&.is_admin?" &&
      call.name==:find && call.arguments.slice=="params[:id]" && guard.predicate.slice=="@user && #{last.slice}"
    labels=model=="Story" ? %w[story_id_first id_first] : %w[id_first]
    paths=labels.to_h do |prefix|
      label="#{host}/#{prefix}"
      needs=%w[admin preload params lookup find instantiate preload_associations].map{|op|"#{label}/preserves_truth/#{op}"}
      needs+=%w[standard_missing Array/missing/id Array/missing/story_id Array/missing/current_vote=]
      [label,needs]
    end
    row=Finder259.bounds(host,model,paths,held)
    row.merge!(path:,origin:,name:,locations:[first,fallback.predicate,call.receiver,call.arguments,call,guard.predicate,*guard.statements.body,last].map{|n|[n.location.start_offset,n.location.end_offset,n.slice]})
    rows<<row
  end
  abort unless rows.size==4
  p rows.map{|r|[r[:host],r[:result]]}
  File.write("#{root}/finder259.json",JSON.pretty_generate({pins:,rows:}))
end
