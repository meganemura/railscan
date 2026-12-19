require_relative "forward_catalog"
app,base,out=ARGV
def nodes(src)
  t=Prism.parse(src)
  raise unless t.success?
  xs=[t.value]
  xs.each{|x|xs.concat(x.compact_child_nodes)}
  xs
end
def one(xs)
  raise unless xs.one?
  xs.first
end
def method_body(xs,name)
  one(xs.grep(Prism::DefNode).select{|x|x.name==name}).body
end
model=nodes(pin("#{app}/app/models/oauth/client.rb","7772d76ebeeee0dffe2d6d50fd65b7631d036d09d9d75c8da7fd5e003f1ad890"))
controller=nodes(pin("#{app}/app/controllers/oauth/clients_controller.rb","75485d21f63d4aef412f3982b4d09a9624b4f7b872fef6da152fa886a463bdfd"))
branch=one(method_body(controller,:create).body)
assign,render=branch.statements.body
raise unless assign.slice=="client = Oauth::Client.register(client_metadata)" &&
  render.slice=="render json: client.registration_response, status: :created" && branch.statements.body.size==2
reg=method_body(model,:register)
raise unless reg.rescue_clause && !reg.ensure_clause
guard=one(reg.statements.body)
create=one(guard.subsequent.subsequent.statements.body)
raise unless create.name==:create! && create.slice.end_with?("redirect_uris: metadata[:redirect_uris]")
[guard,reg.rescue_clause.statements.body.first].each do |g|
  while Prism::IfNode===g
    raise unless one(g.statements.body).name==:raise
    g=g.subsequent
  end
  tail=one(g.statements.body)
  raise unless tail.name==:raise || tail.equal?(create)
end
raise unless model.any?{|x|Prism::CallNode===x && x.slice=="validate :redirect_uris_are_safe"}
valid=one(method_body(model,:redirect_uris_are_safe).body)
raise unless valid.predicate.slice=="!redirect_uris.is_a?(Array) || redirect_uris.empty? || redirect_uris.size > REDIRECT_URIS_MAXIMUM"
raise unless valid.subsequent.predicate.slice=="!redirect_uris.all? { safe_redirect_uri?(it) }"
[valid,valid.subsequent].each{|g|raise unless one(g.statements.body).slice.start_with?("errors.add :redirect_uris,")}
raise unless one(method_body(model,:registration_response).body).name==:compact
r=JSON.parse(pin("#{base}/decoded.json","1b4f85dcf35cebe6a648ad16e14bb2b886a110f97737cf03b4eaff884b7c9813")).fetch(540)
fallback=r.fetch("decoded")
narrow=fallback.sub("?redirect_uris: ::oauth_json_value","redirect_uris: ::Array[::String]")
Dir.mkdir(out)
# Standalone type at the render argument only, never a global replacement.
File.write("#{out}/render.rbs","type registration_payload = #{narrow}\n")
record=one(RBS::Parser.parse_signature(File.read("#{out}/render.rbs")).last).type
raise unless record.fields.fetch(:redirect_uris).to_s=="::Array[::String]" &&
  RBS::Parser.parse_type(fallback).optional_fields.fetch(:redirect_uris).to_s=="::oauth_json_value"
%w[DatedDocument CompactJson RegisterPath].each do |unit|
  FileUtils.cp("#{__dir__}/#{unit}.lean",out)
  Dir.chdir(out) do
    abort unless system({"LEAN_PATH"=>Dir.pwd},"lean","-o","#{unit}.olean","#{unit}.lean")
  end
end
File.write("#{out}/path.json",JSON.generate({slot:542,site:render.location.start_line,
  source:create.slice,narrow:,fallback:,requires:["registered dispatch","validation ran",
    "no swallowed rollback","no intervening change","same receiver","other fields retain contracts"]}))
