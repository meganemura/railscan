require_relative "normal_set"
require "prism"
require "json"
require "digest"
out=ARGV.fetch(0)
held=ENV.fetch("HOLD","").split(",")
plan={
  "user"=>{"has_2fa?"=>"presence","recently_invited_by?"=>"time equality"},
  "vote"=>{"on_story?"=>"presence"},
  "read_ribbon"=>{"is_unread?"=>"time equality"},
  "application_controller"=>{"agent_is_spider?"=>"string_match","clear_session_cookie?"=>"negation enumerable flash"},
  "story"=>{
    "accepting_comments?"=>"negation persistence time","comments_closing_soon?"=>"time",
    "has_suggestions?"=>"association","disownable_by_user?"=>"negation equality time",
    "is_recent?"=>"time","headline?"=>"presence equality","subhead?"=>"presence equality",
    "show_score_to_user?"=>"moderator negation","send_referrer?"=>"time negation",
    "is_flaggable?"=>"time","is_editable_by_user?"=>"time","url_is_editable_by_user?"=>"moderator"
  },
  "comment"=>{
    "current_flagged?"=>"vote_equality","current_upvoted?"=>"vote_equality",
    "has_been_edited?"=>"time","is_disownable_by_user?"=>"time equality",
    "is_flaggable?"=>"time","is_editable_by_user?"=>"time","show_score_to_user?"=>"time negation"
  }
}
rows=[]
File.readlines("#{__dir__}/pred.pins",chomp:true).each do |line|
  pin,path=line.split
  model=File.basename(path,".rb")
  src=File.read("#{out}/#{path}")
  raise unless pin==Digest::SHA256.hexdigest(src)
  tree=Prism.parse(src).value
  sig=File.read("tmp/pre-pred/#{model}.rbs")
  plan.fetch(model).each do |name,rule|
    nodes=[]
    tree.breadth_first_search{|n|nodes<<n if Prism::DefNode===n && !n.receiver && n.name.to_s==name; false}
    raise name unless nodes.one?
    needs=rule.split+%w[ordinary_inputs stable_dispatch]
    leaves=[]
    result=NormalSet.new do |expr|
      # These contracts are conditional on this exact reviewed body and its input domain.
      if Prism::CallNode===expr
        tags=case expr.name
        when :match then [:match,:nil]
        when :created_at then [:timestamp,:nil]
        when :present?,:blank?,:any?,:all?,:empty?,:!, :new_record?,:is_moderator?,:before?,:after?,:==,:!=,:<,:>,:<=,:>= then [:false,:true]
        end
        leaves<<[expr.location.start_offset,expr.slice,tags]
        tags
      end
    end.body(nodes.first.body)
    type=case result.sort
    when %i[false true] then "bool"
    when %i[false nil true] then "bool?"
    when %i[match nil true] then "(true | ::MatchData | nil)"
    else raise [name,result].inspect
    end
    active=(needs & held).empty?
    if active
      raise name unless sig.sub!(/^(  (?:private )?def #{Regexp.escape(name)}: .* -> )untyped$/){$1+type}
    end
    rows<<{result:,leaves:,pin:,path:,name:,line:nodes.first.location.start_line,body:nodes.first.body.slice,needs:,type:,active:,verified:false}
  end
  File.write("#{out}/sig/sigfactory/#{model}.rbs",sig)
end
File.write("#{out}/pred.json",JSON.pretty_generate({rows:,held:}))
