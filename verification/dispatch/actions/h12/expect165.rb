require "json"
require "digest"
require_relative "params42"
root=ARGV.fetch(0)
held=ENV.fetch("HOLD","").split(",")
base=File.read("tmp/pre160/parameters.rbs")
routes="verification/targets/lobsters/config/routes.rb"
route_hash=Digest::SHA256.file(routes).hexdigest
# Reviewed member routes, default :id, and before_action only set.
entries={
  "app/controllers/mod_mails_controller.rb"=>["252c920fa6bf78bef086b727a764fb4d411e210f54cb2c115efc589efc39410f",261,%w[show]],
  "app/controllers/mod/mails_controller.rb"=>["6e34f4756e157635f85e2dde00533e8bd6306f125bf825d3719dc0afc251f374",284,%w[show edit update set_mod_mail]]
}
rows=[]
Dir["#{root}/app/**/*.rb"].each do |file|
  tree=Prism.parse_file(file)
  raise if tree.failure?
  stack=[tree.value]
  while n=stack.pop
    stack.concat(n.compact_child_nodes)
    next unless n.is_a?(Prism::CallNode) && n.name==:expect
    raise unless send_form?(n,:expect) && n.receiver&.slice=="params" && n.arguments.arguments.one?
    key=n.arguments.arguments.first
    deps=contract(n)
    deps += %w[permitted_result standard_merge standard_except] if deps
    entry=nil
    if deps
      filter=key.elements.first.key.unescaped
      raise unless /\A[a-z_]+\z/.match?(filter)
    else
      raise unless key.is_a?(Prism::SymbolNode)
      filter=nil
      raise unless key.unescaped=="id"
      entry=entries.fetch(file.delete_prefix("#{root}/"))
      deps=%w[controller_params single_scalar default_member_id route_priority closed_actions stable_callbacks unchanged_params]
      held << "default_member_id" unless entry.first==Digest::SHA256.file(file).hexdigest &&
        route_hash=="da7be26acc34560cfaa7b6d25092b67731d0ab26be22e0be0616df076b9b441a"
    end
    rows << {entry:,route_hash:,file:,digest:Digest::SHA256.file(file).hexdigest,offset:n.location.start_offset,filter:,deps:,active:!held.intersect?(deps)}
  end
end
raise unless rows.size==5
rows.each{|r|r[:active]=!held.intersect?(r[:deps])}
types=rows.select{|r|r[:active]}.map do |r|
  if r[:filter]
    "(#{r[:filter]}: ::Array[::Symbol]) -> (::ActionController::Parameters & ::_AllowedParameters)"
  else
    "(:id) -> ::String"
  end
end.uniq
body=base.sub(/^(  def expect: )(.*)$/){$1+(types+[$2]).join("\n             | ")}
File.write("#{root}/sig/sigfactory/action_controller/parameters.rbs",body)
File.write("#{root}/expect165-proof.json",JSON.pretty_generate(rows))
