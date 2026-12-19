require_relative "member_forward"
row = {"controller"=>"::ItemsController","action"=>"update","path"=>"config/routes.rb","line"=>1}
source = "resources :items, only: %i[ show update ]"
ok = ->(rs,s) { MemberForward.member(rs,s,"ItemsController","update") }
raise unless ok.call([row,row],source)
raise if ok.call([row,row.merge("line"=>2)],source+"\nresource :item")
raise if ok.call([],source)
raise if ok.call([row],source+", param: :slug")
raise if ok.call([row],source.sub("resources","resource"))
raise if ok.call([row.merge("reason"=>"missing")],source)
infer = ->(s) { MemberForward.infer(Prism.parse(s).value.statements.body.first) }
raise unless infer.call("Item.active.lookup(params[:id])")
raise if infer.call("Item.active.lookup(params[:other])")
raise if infer.call("Item.active.lookup(params[:id].to_i)")
raise if infer.call("receiver.active.lookup(params[:id])")
puts "member forward OK"
