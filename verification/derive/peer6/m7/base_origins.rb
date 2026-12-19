require_relative "origin_index"
require_relative "check_branch_cover"
require "rbs"

def base_origins(root,app,projection,rows,rules,seeds,rev,out)
  files={
    "app/controllers/concerns/active_storage_authorization.rb"=>"fbc097f85b64b008f39a6011f274a8f9172f46c6ff6829fc745757bfb721c9a7",
    "app/controllers/concerns/authentication.rb"=>"49b593a56cb1bfe69adce50c7d749aaac76cc687db4e57b05254ae8ac5161755",
    "app/controllers/concerns/authentication/session_lookup.rb"=>"972b95b4cbe74908848890ce791cdf6dbb891f8b4320b6aabd2db7d42310f580",
    "app/models/book.rb"=>"d5004abb314af07b6c5676dee67bd00e4f55039cd4e92d84232394bc03aca329",
    "app/models/book/accessable.rb"=>"918b58c693d88d65a0d9672711d044760264668965ecd52c78ea0fb0baa21515",
    "app/models/embed_provider.rb"=>"8c8148071cbc33fd5bae85a7ec3b2e0c27cfe2c4489a58182136fd8bb62a45ec",
    "app/models/first_run.rb"=>"187ccb11baba60cad7308244149a2a44696f9b75da4a6dc199bd7c39831e9944",
    "app/models/leafable.rb"=>"68b52259a2474c84ce7ee387614ee426e9aabb1ec11435c5009384f362665903",
    "app/models/oauth/access_token.rb"=>"697ecc13510dd867ae9247b3938ec21c1856dd0f4b752e1bdbb4ad6f3a275aef",
    "app/models/oauth/client_metadata_document.rb"=>"e5bc41cecdb67e5e4e9971f0984f54f42aa02bc8ca6e9535094953a45f755c74",
    "app/models/oauth/mcp_server.rb"=>"07719da62b0ac9f7c509fd441cfc3942c20bc3d2982829923008e1953e0d5b49",
    "app/models/session.rb"=>"030b372dd294692280946880335a43f58f82a420d5589aa9d7dbb40519185ba2",
    "app/models/user.rb"=>"32b22104212d2ef239af7c9f77ecbd77bda22505e9b2c5a57ed6c1ee25895fc3",
    "app/controllers/oauth/authorizations_controller.rb"=>"9fa4ef0dbfbb72e702b17d058e0cc8e64be969fd77f3f39dbde333bbdd2d127d",
    "db/schema.rb"=>"2477db73b5890ce2ff046f87e1c0bf62a1c9079fc3d90ce1df0fdbf4178d3408",
    "Gemfile.lock"=>"b8722006a1b9257352e356b0ffdbc9cffb80c65472e0ab48c9969fca98dc364c",
  }
  api={
    "rails/redirecting.rb"=>"a0a65fbe59e6e0648a355f4d1e2eba42fa410da50ee0a8e3373e0d1016fe0675",
    "rails/head.rb"=>"bcdda86dad7ccf0d363ab693e43188d37b5faac4aa0221c9939a605ccf179b17",
    "rails/instrumentation.rb"=>"f7b3a80bb08ed39e03a4f103bac2c2619d0fc34437517895cb7bc1ad68666298",
    "rails/rendering.rb"=>"967fd7e73e34f2d56c442e4b349e8a159c0a112dc6c55dca0bf4c7be7471b689",
  }
  api.each{|file,sha|verified("#{root}/#{file}",sha)}
  definitions=Hash.new{|h,k|h[k]=[]}
  files.each do |file,sha|
    raw=verified("#{app}/#{file}",sha)
    next unless file.start_with?("app/")
    parse=Prism.parse(raw.force_encoding("UTF-8"))
    raise file unless parse.success?
    OriginIndex.index(parse.value).each do |span,(*key,node)|
      definitions[key]<<[file,sha,span,node]
    end
  end
  log,ok=Open3.capture2e({"LEAN_PATH"=>File.expand_path(rev)},"lean","#{__dir__}/BaseExit.lean")
  raise log unless ok.success? && !log.include?("sorryAx")
  routes={}
  add=lambda do |id,types,deps,premise|
    row=rows.fetch(id-2)
    key=row.fetch("key")
    hits=definitions[key.take(3)]
    raise [id,key,hits.size].inspect unless hits.one? && key.last=="return" && !rules.key?(id)
    file,sha,span,node=hits.first
    if [121,509].include?(id)
      cond=node.body.body.fetch(0)
      raise unless node.body.body.one? && cond.is_a?(Prism::IfNode)
      arms=[cond.statements,cond.subsequent.statements].map{|s|s.body.last.name}
      raise unless arms=={121=>[:request_token_authentication,:redirect_to],509=>[:redirect_to_client,:render]}.fetch(id)
    end
    seeds[740000+id]=["normal_exit",file,sha,span,premise]
    rules[id]={head:id,needs:[740000+id,*deps],current:true,type:row.fetch("type"),stage:"base_exit"}
    routes[id]=types.map{|t|[t]}
  end
  seeds[750001]=["rails_head",api,"ordinary head normal true; no earlier escape"]
  seeds[750002]=["rails_redirect",api,"ordinary redirect_to default integer status assignment; wrappers preserve result"]
  seeds[750003]=["single",files.fetch("db/schema.rb"),"ordinary single-record ActiveRecord constructor; no array inputs"]
  seeds[750004]=["query",files.fetch("db/schema.rb"),"ordinary scoped find_by returns one record or nil"]
  add.call(122,["true"],[750001],"header assignment followed by forbidden head")
  add.call(124,["true"],[750001,122],"unauthorized head or request_full_access; no predicate escape")
  add.call(121,%w[true ::Integer],[124,750002],"no guard return; login prefix preserves continuation")
  add.call(507,["::Integer"],[750002],"URI setup followed by external redirect")
  add.call(509,%w[::Integer ::String],[507],"verified redirect, otherwise normal non-streaming HTML render, no guard escape")
  add.call(147,%w[::Session nil],[750004],"cookie absent or lookup")
  add.call(159,%w[::Access nil],[750004],"book association access lookup")
  add.call(466,%w[::Oauth::AccessToken nil],[750004],"missing or invalid token skips lookup")
  add.call(464,%w[::Oauth::AccessToken nil],[466],"active guard retains local token, no rebind")
  add.call(869,["::Session"],[750003],"single keyword create!")
  add.call(158,["::Leaf"],[750003],"collection create! after hash merge")
  add.call(324,["::User"],[750003],"single User.new, administrator not rebound across transaction, ordinary tap")
  add.call(911,["::Set[::Integer]"],[],"non-null integer book_id pluck, standard to_set and stable memo, no incompatible mutation")
  add.call(407,%w[::Book nil],[],"book or safe edit.leaf.book, singular associations only")
  add.call(78,["::Array[::Book]"],[407],"finite returning recursive calls, standard flat_map/compact, closed attachment owners or nil")
  add.call(310,%w[::String nil],[],"conditional interpolation or implicit nil")
  add.call(317,%w[::URI::HTTPS nil],[],"standard HTTPS test; early exits and InvalidURIError rescue nil")
  add.call(322,["::EmbedProvider::Resolution"],[],"ordinary Resolution.new and freeze")
  add.call(683,["::String"],[],"validated URI to_s; invalid branches raise")
  add.call(686,%w[::String nil],[683],"configuration guard false yields implicit nil")
  add.call(584,["::Float"],[],"clock_gettime without unit returns Float")
  add.call(575,["::String"],[],"mutable string buffer retains identity across chunk appends, no rebind or block escape")
  check_branch_cover(rows,routes,out,source:projection)
end
