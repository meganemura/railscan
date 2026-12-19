require_relative "inventory"
require "open3"
root,out,*cut=ARGV
rows=Inventory.sources(root)
raise unless Digest::SHA256.hexdigest(JSON.generate(rows.map{_1.values_at(:key,:path,:sha,:site,:params)}))==
  "52f14c175d3e9c0ffd2d5dde4054ca9a60710d18dea43439b912a89a5956a81f"
Dir.mkdir(out)
# Only direct definitions in lexical class/module bodies.
owners={}
visit=lambda do |body,path,kind,single=false|
  visibility=:public
  body.each do |n|
    case n
    when Prism::ClassNode,Prism::ModuleNode
      visit.call(n.body&.body||[],path,n.type==:class_node ? "class" : "module")
    when Prism::SingletonClassNode
      visit.call(n.body&.body||[],path,kind,true) if Prism::SelfNode===n.expression
    when Prism::CallNode
      if n.name==:class_methods && !n.receiver && !n.arguments && Prism::BlockNode===n.block &&
          %w[app/models/book/accessable.rb app/models/leaf/searchable.rb app/models/leafable.rb app/models/oauth/scoped.rb].include?(path)
        raise unless File.read("#{root}/#{path}").include?("extend ActiveSupport::Concern")
        visit.call(n.block.body.body,path,"module")
      end
      visibility=n.name if !n.receiver && !n.arguments && [:private,:public,:protected].include?(n.name)
    when Prism::DefNode
      owners[[path,n.location.start_offset]]=[kind,visibility,single] unless n.receiver
    end
  end
end
rows.map{_1[:path]}.uniq.each{|p|visit.call(Prism.parse(File.binread("#{root}/#{p}")).value.statements.body,p,nil)}
types={"empty"=>"nil","literal"=>"nil","present"=>"bool","permit"=>"::ActionController::Parameters"}
schema=File.read("#{root}/db/schema.rb")
models={"book"=>"Book","user"=>"User","leaf"=>"Leaf","oauth/client"=>"Oauth::Client"}
models.each do |path,klass|
  src=File.read("#{root}/app/models/#{path}.rb")
  raise unless src.lines.include?("class #{klass} < ApplicationRecord\n")
  raise unless schema.include?('create_table "'+path.tr("/","_").sub("leaf","leave")+'s",')
  raise if %w[book user].include?(path) && !src.include?("has_many :leaves,")
  types[path.split("/").last]="::#{klass}"
end
inputs={"transform"=>"::String?","compare"=>"::Oauth::Client?","digest"=>"::String"}
types.merge!("transform"=>"::String","compare"=>"bool","digest"=>"::String")
types["guardHead"]="true?"
types.merge!("expiry"=>"bool","status"=>"bool","relation"=>"::ActiveRecord::Relation")
user_src=File.read("#{root}/app/models/user.rb")
leaf_src=File.read("#{root}/app/models/leaf.rb")
position=File.read("#{root}/app/models/concerns/positionable.rb")
raise unless user_src.include?("scope :active, -> { where(active: true) }") &&
  user_src.include?("scope :ordered, -> { order(:name) }") &&
  leaf_src.include?("enum :status, %w[ active trashed ]") &&
  leaf_src.include?("scope :with_leafables, -> { includes(:leafable) }") &&
  leaf_src.include?("include Editable, Positionable, Searchable") &&
  position.include?("scope :positioned, -> { order(:position_score, :id) }")
inputs.merge!("formatWords"=>"::String?", "sanitize"=>"::String?", "plain"=>"::String?",
  "pathCheck"=>"::String?", "traversal"=>"::String", "patterns"=>"::Array[::String]")
types.merge!("formatWords"=>"::String?", "sanitize"=>"::String?", "plain"=>"::String",
  "pathCheck"=>"bool", "traversal"=>"bool", "patterns"=>"::Array[::Regexp]")
inputs["highlight"]="::String?"
types["highlight"]="::Array[::String]"
inputs["terms"]="::String"
types["terms"]="::Array[::String]"
inputs.merge!("title"=>%w[::Leaf ::Book], "display"=>%w[::Leaf ::String? ::String?])
types.merge!("title"=>"::String","display"=>"::String?")
inputs.merge!("response"=>%w[::Oauth::AccessToken ::Oauth::RefreshToken],
  "verify"=>%w[::String? ::String], "challenge"=>"::String", "validCode"=>"::String?")
types.merge!("response"=>"{ access_token: ::String?, token_type: \"Bearer\", expires_in: ::Integer, refresh_token: ::String?, scope: ::String? }", "verify"=>"bool", "challenge"=>"::String", "validCode"=>"bool")
keywords={"access"=>"::Access?", "existsAccess"=>"bool", "editable"=>"bool?"}
keywords.each_key { inputs[_1]="::User?" }
types.merge!(keywords)
inputs["role"]="::User"
types.merge!("role"=>"::String","administrator"=>"bool")
keywords.merge!("visibleBooks"=>"::ActiveRecord::Relation","userBooks"=>"::ActiveRecord::Relation")
inputs.merge!("visibleBooks"=>"::User?", "userBooks"=>"::User?", "filterChars"=>"::String",
  "quoteWords"=>"::String", "cleanQuery"=>"::String?", "joinQuery"=>"::String", "runQuery"=>"::String?")
types.merge!(keywords).merge!("filterChars"=>"::String","quoteWords"=>"::String","cleanQuery"=>"::String?",
  "joinQuery"=>"::ActiveRecord::Relation","runQuery"=>"::ActiveRecord::Relation")
cut << "visibleBooks" if cut.include?("userBooks")
cut << "cleanQuery" unless (cut & %w[filterChars quoteWords]).empty?
cut << "runQuery" unless (cut & %w[cleanQuery joinQuery]).empty?
cut.concat(%w[highlight display]) unless (cut & %w[cleanQuery joinQuery]).empty?
inputs["navigation"]=%w[::Leaf bool bool]
types["navigation"]="::ActiveSupport::SafeBuffer"
factories={"::Oauth::AccessToken"=>"makeAccess","::Oauth::RefreshToken"=>"makeRefresh",
  "::Oauth::AuthorizationCode"=>"makeCode"}
types.merge!("leafName"=>"::ActiveSupport::StringInquirer","inquiry"=>"::ActiveSupport::StringInquirer","ids"=>"::Set[::Integer?]",
  "secretText"=>"::String","cipher"=>"::ActiveSupport::MessageEncryptor",
  "editor"=>"bool","setInquiry"=>"::ActiveSupport::StringInquirer")
inputs.merge!("editor"=>"::Book","setInquiry"=>"::Symbol")
cache={
  "@authenticated_by"=>["inquiry",'"".inquiry'],
  "@leafable_name"=>["leafName","ActiveModel::Name.new(self).singular.inquiry"],
  "@editor_book_ids"=>["ids","accesses.editor.pluck(:book_id).to_set"],
  "@pepper"=>["secretText",'Rails.application.key_generator.generate_key("oauth/token_digester")'],
  "@encryptor"=>["cipher",'ActiveSupport::MessageEncryptor.new Rails.application.key_generator.generate_key("oauth/refresh_token_successor", 32)']
}
writes=Hash.new { |h,k| h[k]=[] }
scan=lambda do |n|
  if n.type.to_s.start_with?("instance_variable_") && n.type.to_s.end_with?("write_node")
    writes[n.name.to_s]<<n.slice
  end
  n.compact_child_nodes.each { scan.call(_1) }
end
rows.each { scan.call(_1[:node]) }
raise unless writes["@authenticated_by"].sort==['@authenticated_by = method.to_s.inquiry','@authenticated_by ||= "".inquiry'].sort
cut << "digest" if cut.include?("secretText")
cut << "editor" unless (cut & %w[ids administrator]).empty?
cut << "inquiry" if cut.include?("setInquiry")
factoryKeys={}
cut << "factory" unless (cut & %w[digest generator rawString]).empty?
cut << "rawString" if cut.include?("generator")
types.merge!("slugText"=>"::String","oneUpdated"=>"bool","fresh"=>"bool","grace"=>"bool","fast"=>"bool")
cut.concat(%w[fresh grace]) if cut.include?("present")
# Closed WB host set. These bindings are static candidates, not boot observations.
def require_fragments(root,path,*fragments)
  text=File.read("#{root}/app/models/#{path}.rb")
  raise path unless fragments.all? { text.include?(_1) }
end
require_fragments(root,"leaf","include Editable, Positionable, Searchable",
  "positioned_within :book, association: :leaves, filter: :active","belongs_to :book")
require_fragments(root,"concerns/positionable","scope :before,", "scope :after,",
  "positioning_parent.send(association).send(filter).positioned","all_positioned_siblings.excluding(self)")
require_fragments(root,"leaf/editable","has_many :edits")
require_fragments(root,"edit","belongs_to :leaf","scope :before,","scope :after,")
require_fragments(root,"leafable","has_one :book, through: :leaf","has_one :edit","has_one :leaf,")
require_fragments(root,"oauth/access_token","belongs_to :refresh_token")
require_fragments(root,"oauth/refresh_token","belongs_to :client")
require_fragments(root,"account","class Account < ApplicationRecord")
types.merge!("neighbor"=>"::Leaf?", "editNeighbor"=>"::Edit?", "firstAccount"=>"::Account?",
  "owning"=>"::Book?", "clientOf"=>"::Oauth::Client?", "trashEdit"=>"::Edit", "ordinal"=>"::Integer")
cut.concat(%w[neighbor ordinal]) if cut.include?("positionable")
cut.concat(%w[editNeighbor trashEdit owning]) if cut.include?("edits")
types.merge!("flagSet"=>"true","flagClear"=>"false","flagRead"=>"bool?")
raise unless writes["@rebalance_required"].sort==["@rebalance_required = false","@rebalance_required = true"]
cut << "flagRead" unless (cut & %w[flagSet flagClear]).empty?
types.merge!("joinCode"=>"::String","resetCode"=>"true?", "persist"=>"true?",
  "poll"=>"bool","recordUse"=>"bool?","deny"=>"bool","approve"=>"bool",
  "revokeMany"=>"::Integer","revokeOne"=>"::Integer")
inputs.merge!("approve"=>%w[::User bool],"revokeMany"=>"::String | ::Array[::String]")
cut << "resetCode" if cut.include?("joinCode")
cut << "approve" if cut.include?("digest")
cut << "revokeOne" if cut.include?("revokeMany")
types.merge!("grantScope"=>"::String?", "normalizeScope"=>"::String",
  "withoutAdmin"=>"::String?", "scopeValue"=>"::String?", "scopeTest"=>"bool")
inputs.merge!("grantScope"=>%w[::String? ::User bool], "normalizeScope"=>"::String?", "withoutAdmin"=>"::String?")
cut << "grantScope" if cut.include?("administrator")
cut << "approve" if cut.include?("grantScope")
cut << "scopeValue" if cut.include?("withoutAdmin")
types.merge!("redirectStatus"=>"::Integer","renderText"=>"::String","renderToken"=>"::String",
  "renderError"=>"::String","sendHead"=>"true","accessHead"=>"true")
inputs.merge!("renderError"=>"::Oauth::Error","accessHead"=>"::String")
cut << "renderToken" if cut.include?("response")
cut.concat(%w[renderText renderToken renderError]) if cut.include?("renderer")
types.merge!("rescueRedirect"=>"::Integer","maybeRedirect"=>"::Integer?","splitStatus"=>"::Integer | true",
  "tokenHead"=>"true","splitAuth"=>"::Integer | true")
cut << "tokenHead" if cut.include?("accessHead")
cut << "splitAuth" if cut.include?("tokenHead")
cut.concat(%w[rescueRedirect maybeRedirect splitStatus splitAuth]) if cut.include?("redirectStatus")
def terminal(node)
  return "skip" unless node
  return unless Prism::CallNode===node && !node.receiver && !node.block
  return "redirect" if node.name==:redirect_to && node.arguments&.arguments&.one? &&
    Prism::CallNode===node.arguments.arguments.first && node.arguments.arguments.first.name.to_s.end_with?("_url")
  return "sent" if node.slice.match?(/\Ahead :\w+\z/)
  return "access" if node.slice=="request_full_access"
  "token" if node.slice=="request_token_authentication"
end
types.merge!("bareJson"=>"nil","barePair"=>"nil","bareMarkdown"=>"nil","bareThree"=>"nil",
  "redirectJson"=>"::Integer | ::String","redirectBare"=>"::Integer?",
  "redirectHead"=>"::Integer | true","bookErrors"=>"true | ::String","listErrors"=>"true | ::String")
inputs.merge!("bookErrors"=>"::Book","listErrors"=>"::Array[::String]")
cut.concat(%w[redirectJson bookErrors listErrors]) if cut.include?("renderer")
cut.concat(%w[redirectJson redirectBare redirectHead]) if cut.include?("redirectStatus")
# Normal non-streaming ERB/Jbuilder result. Lookup and layout remain premises.
VIEW_SHA={
  "oauth/device_verifications/denied.html.erb"=>"9285d0be94cd03996220fd6d6cbed48fbcb576073b10084c6374f8d6a66d5779",
  "oauth/device_verifications/approved.html.erb"=>"1d991ae2384c46c01c825e7510e563ee307da9e81718e68668b93df87ef867d7",
  "oauth/device_verifications/confirm.html.erb"=>"528b312e69a836346e8fc981a4ae20cb31ec109a1d09bad42b22bc59b30c1f53",
  "action_text/markdown/uploads/create.json.jbuilder"=>"ca0fb87d9521788e09c293e3340ff33599de848cae836608e12086f27278ca0e",
  "oauth/authorizations/rate_limited.html.erb"=>"28fc506fde4a71cf5457dbe9e8fc845f8395dd212769cbe141d0a1e9576feee9",
  "oauth/device_verifications/show.html.erb"=>"5e5be6fbcf5b762df140db574f5e76168deeac6531e2b3e6324aad432cb392c7",
  "sessions/new.html.erb"=>"87e712959af1e568972e642e76a2b298f614ff78b94f7a57d4133ce50666550b",
  "searches/show.json.jbuilder"=>"d160a08210b035f9738c3f5b2312a45c99dbd0505278d1a06f504d81bd48e0eb",
  "leafables/create.turbo_stream.erb"=>"7878c757e68e29bd2afc8d812d752f8d61bc720662172e4583b528f537b23906",
  "leafables/destroy.turbo_stream.erb"=>"f8e48eecf4ff0582d5cead5804e5ae5cf4375458d6b83ed2f69ba7a906f5b8b2",
  "leafables/show.json.jbuilder"=>"8964a1d008be2490be45cb295eaa325f67d562603b6d1f4cd4186480baab3fac",
}
types.merge!("viewText"=>"::String","viewStatus"=>"::String","searchView"=>"::String",
  "createView"=>"true | ::String","destroyView"=>"::Integer | ::String | true")
inputs["viewStatus"]="::Symbol"
cut.concat(%w[viewText viewStatus searchView createView destroyView]) unless (cut & %w[renderer template]).empty?
cut << "destroyView" if cut.include?("redirectStatus")
def view(r,file)
  (r[:templates]||={})[file]=VIEW_SHA.fetch(file)
  "view"
end
def formats(r,call)
  return if call.receiver || call.arguments || !call.block || call.block.parameters&.slice!="|format|"
  arms=call.block.body.body.map do |arm|
    return unless Prism::CallNode===arm && arm.receiver&.slice=="format" && !arm.arguments
    effect="skip"
    if arm.block
      return if arm.block.parameters || arm.block.body.body.size!=1
      send=arm.block.body.body.first
      effect=terminal(send)
      effect="text" if Prism::CallNode===send && send.slice.start_with?("render json: ")
      if Prism::CallNode===send && !send.receiver && !send.block
        case [r[:key].first,arm.name,send.slice]
        when ["::Books::SearchesController",:json,'render "searches/show"']
          effect=view(r,"searches/show.json.jbuilder")
        when ["::LeafablesController",:turbo_stream,"render"]
          effect=view(r,"leafables/#{r[:key].last}.turbo_stream.erb") if %i[create destroy].include?(r[:key].last)
        when ["::LeafablesController",:json,"render :show, status: :created"]
          effect=view(r,"leafables/show.json.jbuilder")
        end
      end
      return unless effect
    end
    "#{arm.name}/#{effect}"
  end
  rule=case arms
  when %w[json/view] then "searchView"
  when %w[turbo_stream/view html/sent json/view] then "createView"
  when %w[turbo_stream/view html/redirect json/sent] then "destroyView"
  when %w[json/skip] then "bareJson"
  when %w[html/skip json/skip] then "barePair"
  when %w[html/skip md/skip] then "bareMarkdown"
  when %w[html/skip md/skip json/skip] then "bareThree"
  when %w[html/redirect json/text] then "redirectJson"
  when %w[html/redirect json/skip] then "redirectBare"
  when %w[html/redirect json/sent] then "redirectHead"
  when %w[html/sent json/text]
    return unless r[:params]==["book"] || r[:params]==["errors"]
    r[:params]==["book"] ? "bookErrors" : "listErrors"
  end
  return unless rule && (r[:params].empty? || rule.end_with?("Errors"))
  r[:formats]=arms
  rule
end
types.merge!("bookCreate"=>"::Integer | ::String | true", "bookUpdate"=>"::Integer | ::String | true")
cut.concat(%w[bookCreate bookUpdate]) unless (cut & %w[bookErrors renderer redirectStatus]).empty?
def book_flow(r,b)
  return unless r[:key].first=="::BooksController" && r[:params].empty? && Prism::StatementsNode===b
  tail=b.body.last
  if Prism::IfNode===tail && tail.predicate.slice=="book.save" &&
      tail.subsequent&.statements&.body&.last&.slice=="render_errors book"
    response=tail.statements.body.last
    return unless response.name==:respond_to && formats(r,response)=="redirectJson"
    r[:formats]=nil
    r[:flow]=%w[success/html/redirect success/json/text failure/errors]
    "bookCreate"
  elsif Prism::CallNode===tail && tail.name==:respond_to && !tail.receiver && !tail.arguments &&
        tail.block&.parameters&.slice=="|format|"
    arms=tail.block.body.body
    return unless arms.size==2 && arms.map(&:name)==[:html,:json] &&
      arms.all? { |n| n.receiver.slice=="format" && n.block && !n.block.parameters && !n.arguments }
    return unless terminal(arms.first.block.body.body.last)=="redirect"
    branch=arms.last.block.body.body.last
    return unless Prism::IfNode===branch && branch.statements.body.last.slice.start_with?("render json: ") &&
      branch.subsequent&.statements&.body&.last&.slice=="render_errors @book"
    r[:flow]=%w[html/redirect json/success/text json/failure/errors]
    "bookUpdate"
  end
end
DEVICE={
  %w[confirm reject_code skip]=>"deviceShow",
  %w[confirm reject_code]=>"deviceCreate",
  %w[reject_code confirm approved reject_code]=>"deviceUpdate",
  %w[denied reject_code]=>"deviceDestroy"
}
DEVICE.each_value { types[_1]=_1=="deviceShow" ? "::String?" : "::String" }
cut.concat(DEVICE.values) if cut.include?("viewText")
def device_paths(node)
  case node
  when Prism::StatementsNode then device_paths(node.body.last)
  when Prism::ElseNode then device_paths(node.statements)
  when Prism::IfNode then device_paths(node.statements)+device_paths(node.subsequent)
  when nil then ["skip"]
  when Prism::CallNode
    return ["unknown"] if node.receiver || node.block
    return ["reject_code"] if node.slice=="reject_code"
    [node.slice.match(/\Arender :(confirm|approved|denied)\z/)&.[](1)]
  else ["unknown"]
  end
end
def controller_exit(r)
  return unless r[:path].start_with?("app/controllers/")
  b=r[:node].body
  return unless b
  walk=lambda do |n|
    !%i[return_node break_node next_node redo_node retry_node].include?(n.type) &&
      n.compact_child_nodes.all? { walk.call(_1) }
  end
  return unless walk.call(b)
  if r[:key].first=="::Oauth::DeviceVerificationsController" && r[:params].empty? &&
      (rule=DEVICE[paths=device_paths(b)])
    (paths- %w[skip reject_code]).each { view(r,"oauth/device_verifications/#{_1}.html.erb") }
    view(r,"oauth/device_verifications/show.html.erb")
    r[:flow]=paths
    return rule
  end
  flow=book_flow(r,b)
  return flow if flow
  if r[:params].empty?
    if Prism::BeginNode===b && (handler=b.rescue_clause) && !b.else_clause && !b.ensure_clause &&
        !handler.subsequent && handler.exceptions.map(&:slice)==["ActiveRecord::RecordNotUnique"]
      pair=[terminal(b.statements.body.last),terminal(handler.statements.body.last)]
      if pair==%w[redirect redirect]
        r[:paths]=pair
        return "rescueRedirect"
      end
    elsif Prism::StatementsNode===b && Prism::IfNode===(test=b.body.last)
      return unless !test.subsequent || Prism::ElseNode===test.subsequent
      pair=[terminal(test.statements.body.last),terminal(test.subsequent&.statements&.body&.last)]
      rule=case pair
      when %w[redirect skip] then "maybeRedirect"
      when %w[redirect sent] then "splitStatus"
      when %w[sent access] then "tokenHead" if r[:key].first=="::Authentication"
      when %w[token redirect] then "splitAuth" if r[:key].first=="::Authentication"
      end
      r[:paths]=pair if rule
      return rule
    end
  end
  return unless Prism::StatementsNode===b
  call=b.body.last
  return formats(r,call) if Prism::CallNode===call && call.name==:respond_to
  return unless Prism::CallNode===call && !call.receiver && !call.block
  case call.name
  when :head
    return "accessHead" if r[:params]==["scope = Oauth::Scoped::FULL"] && call.slice=="head :forbidden"
    "sendHead" if r[:params].empty? && call.slice=="head :ok"
  when :redirect_to
    "redirectStatus" if r[:params].empty? && call.arguments.arguments.one? &&
      Prism::CallNode===call.arguments.arguments.first && call.arguments.arguments.first.name.to_s.end_with?("_url")
  when :render
    file=case [r[:key].first,call.slice]
    when ["::ActionText::Markdown::UploadsController","render :create, status: :created, formats: :json"]
      "action_text/markdown/uploads/create.json.jbuilder"
    when ["::Oauth::AuthorizationsController","render :rate_limited, status: :too_many_requests"]
      "oauth/authorizations/rate_limited.html.erb"
    when ["::Oauth::DeviceVerificationsController","render :show, status: :unprocessable_entity"],
         ["::Oauth::DeviceVerificationsController","render :show, status: :too_many_requests"]
      "oauth/device_verifications/show.html.erb"
    when ["::SessionsController","render :new, status: status"]
      "sessions/new.html.erb" if r[:params]==["status"]
    end
    if file
      view(r,file)
      return r[:params].empty? ? "viewText" : "viewStatus"
    end
    return "renderError" if r[:params]==["error"] && call.slice=="render json: error, status: error.http_status"
    return unless r[:params].empty?
    return "renderToken" if call.slice.start_with?("render json: token_response(")
    "renderText" if call.slice.start_with?("render json: ", "render plain: svg,")
  end
end
# Entry contract from FirstRun; inventories are pinned above. No assertion
# that every Ruby caller satisfies the User/Book input restriction.
types.merge!("demoBook"=>"::Book","demoPages"=>"::Array[::Leaf]","demoManual"=>"::Array[::Leaf]")
inputs.merge!("demoBook"=>"::User","demoManual"=>"::User","demoPages"=>"::Book")
cut.concat(%w[demoPages demoManual]) unless (cut & %w[each pages demoPages]).empty?
cut.concat(%w[demoBook demoManual]) unless (cut & %w[tap demoBook]).empty?
raise unless File.read("#{root}/app/models/leaf.rb").include?("delegated_type :leafable, types: Leafable::TYPES") &&
  File.read("#{root}/app/models/leafable.rb").include?("TYPES = %w[ Page Section Picture ]") &&
  File.read("#{root}/app/models/first_run.rb").include?("DemoContent.create_manual(user)")
types.merge!("demoImages"=>"true | nil","demoLinks"=>"true | nil")
inputs.merge!("demoImages"=>"::Page","demoLinks"=>["::Page","::Hash[::String, ::Page]"])
cut.concat(%w[demoImages demoLinks]) if cut.include?("updateBang")
raise unless schema.include?('create_table "pages"') &&
  File.read("#{root}/app/models/page.rb").include?("class Page < ApplicationRecord")
def demo_rule(r)
  b=r[:node].body
  return unless Prism::StatementsNode===b
  pending=[b]
  until pending.empty?
    n=pending.pop
    return if %i[return_node break_node redo_node retry_node].include?(n.type)
    return if n.type.to_s.start_with?("local_variable_write") && n.name==:book && r[:params]==["book"]
    pending.concat(n.compact_child_nodes)
  end
  tail=b.body.last
  case [r[:key].last,r[:params]]
  when [:attach_images,["page"]], [:localize_ref_links,["page","pages"]]
    return unless tail.slice=="page.update!(body: body)" && b.body.size==3 &&
      b.body[1].slice.start_with?("body = page.body.content.gsub(re) do |match|")
    r[:flow]=%w[Page.body gsub update!]
    r[:params].size==1 ? "demoImages" : "demoLinks"
  when [:create_manual,["user"]]
    return unless b.body.map(&:slice)==["book = create_book(user)","load_markdown_pages(book)"]
    r[:flow]=%w[create_book load_markdown_pages]
    "demoManual"
  when [:create_book,["user"]]
    return unless b.body.one? && tail.name==:tap && tail.block && !tail.arguments &&
      tail.receiver.slice=='Book.create(title: "The Writebook Manual", author: "37signals", everyone_access: true)'
    r[:flow]=%w[Book.create tap]
    "demoBook"
  when [:load_markdown_pages,["book"]]
    return unless tail.name==:each && !tail.arguments && tail.receiver.slice=="book.leaves.pages" &&
      tail.block&.slice=="{ |leaf| localize_ref_links(leaf.page, pages) }"
    r[:flow]=%w[Book.leaves Leaf.pages each/block]
    "demoPages"
  end
end
evidence={}
rbs=+""
rows.each do |r|
  k=r[:key]
  kind,v,single=owners[[r[:path],r[:site][1]]]
  factory=single && k.last==:generate! && factories[k.first]
  next unless kind && v!=:protected && (factory || r[:params].size<=3)
  body=r[:body]
  if (exit_rule=controller_exit(r))
    next unless r.fetch(:templates,{}).all? do |file,sha|
      path=File.join(root,"app/views",file)
      File.file?(path) && Digest::SHA256.file(path).hexdigest==sha
    end
    rule=exit_rule
  elsif single && k.first=="::DemoContent"
    rule=demo_rule(r)
    next unless rule && !cut.include?(rule)
    r[:original_key]=k
    k=r[:key]=[k.first,:singleton,k.last]
  elsif single && k.first=="::Oauth::RefreshToken" && k.last==:revoke_families
    raise unless r[:params]==["family_ids"]
    calls=r[:node].body.body
    raise unless calls.size==2 && calls.all? { |n| n.type==:call_node && n.name==:update_all && !n.block }
    r[:original_key]=k
    k=r[:key]=[k.first,:singleton,k.last]
    rule="revokeMany"
  elsif k.first=="::Oauth::DeviceGrant" && k.last==:approve!
    raise unless r[:params]==["user","admin_confirmed: false"]
    _,write,conditional,tail=r[:node].body.body
    raise unless write.type==:local_variable_write_node && write.name==:approved &&
      write.value.name==:== && write.value.receiver.name==:update_all &&
      write.value.arguments.slice=="1" && conditional.slice=="self.raw_approval_code = raw_approval_code if approved" &&
      tail.slice=="approved" && r[:node].body.body.size==4
    rule="approve"
  elsif r[:params].empty? && body&.start_with?("@") && body.include?("||=")
    stmts=r[:node].body.body
    node=stmts.first
    raise unless stmts.one? && node.type==:instance_variable_or_write_node
    name=node.name.to_s
    rule,rhs=cache.fetch(name)
    raise unless node.value.slice.gsub(/\\\s+/,"")==rhs
    raise unless name=="@authenticated_by" || writes[name]==[body]
    if name=="@leafable_name"
      %w[page section picture].each do |host|
        raise unless File.read("#{root}/app/models/#{host}.rb").include?("include Leafable")
      end
    end
  elsif factory
    r[:original_key]=k
    k=r[:key]=[k.first,:singleton,k.last]
    next if cut.include?("factory")
    rule=factory
    src=File.read("#{root}/#{r[:path]}")
    model=r[:path].split("/").last.delete_suffix(".rb")
    raise unless src.include?("class #{k.first.delete_prefix('::')} < ApplicationRecord")
    table=schema.split(%Q(create_table "oauth_#{model}s",)).fetch(1).split(/^  end/).first
    stmts=r[:node].body.body
    raw=model=="authorization_code" ? "raw_code" : "raw_token"
    raise unless stmts.size==2 && stmts.first.slice=="#{raw} = Oauth::TokenGenerator.#{model}"
    tail=stmts.last
    raise unless tail.name==:tap && tail.receiver.name==:create! && !tail.receiver.receiver &&
      tail.block.body.slice=="it.#{raw} = #{raw}" && src.include?("attr_accessor :#{raw}") &&
      tail.receiver.slice.include?("Oauth::TokenDigester.digest(#{raw})")
    keys=r[:node].parameters.keywords
    raise unless keys.size==r[:params].size
    factoryKeys[rule]=keys.map do |arg|
      opt=arg.type==:optional_keyword_parameter_node
      raise unless opt || arg.type==:required_keyword_parameter_node
      raise if opt && arg.value.slice!=(arg.name==:expires_at ? "EXPIRES_IN.from_now" : "nil")
      (opt ? "?" : "")+arg.name.to_s
    end
    inputs[rule]=keys.map do |arg|
      name=arg.name.to_s
      nullable=arg.type==:optional_keyword_parameter_node && arg.value.slice=="nil"
      type=case name
      when "user","refresh_token","client"
        line=src.lines.find { _1.start_with?("  belongs_to :#{name}") }
        raise unless line && line.include?("optional: true")==nullable
        {"user"=>"::User","refresh_token"=>"::Oauth::RefreshToken","client"=>"::Oauth::Client"}.fetch(name)
      when "expires_at"
        raise unless table.include?('t.datetime "expires_at"')
        "::Time | ::ActiveSupport::TimeWithZone"
      else
        raise unless table.include?('t.string "'+name+'"')
        "::String"
      end
      nullable ? type+"?" : type
    end
    types[rule]=k.first
  elsif k.first=="::Oauth::TokenGenerator"
    rule=case body
    when /\Agenerate :(access_token|refresh_token|authorization_code|device_code|api_token)\z/
      "rawString" if r[:params].empty?
    when '"#{PREFIXES.fetch(type)}#{SecureRandom.hex(TOKEN_BYTES)}"'
      "generator" if r[:params]==["type"]
    end
    next unless rule
    types[rule]="::String"
    inputs[rule]="::Symbol" if rule=="generator"
  elsif r[:params]==["leaf","hotkey: true","for_edit: false"] && k.first=="::BooksHelper"
    stmts=r[:node].body.body
    test=stmts.first
    raise unless stmts.one? && Prism::IfNode===test && Prism::ElseNode===test.subsequent
    [test.statements,test.subsequent.statements].each do |branch|
      call=branch.body.last
      raise unless Prism::CallNode===call && !call.receiver && call.name==:link_to && Prism::BlockNode===call.block
    end
    walk=lambda do |n|
      raise if %i[return_node break_node next_node redo_node].include?(n.type)
      n.compact_child_nodes.each { walk.call(_1) }
    end
    walk.call(test)
    rule="navigation"
  elsif k.first=="::Oauth::Scoped::ClassMethods"
    rule=case k.last
    when :grantable_scope
      raise unless r[:params]==["scope","user:","admin_confirmed:"] &&
        body=="if scope == ADMIN && !(user.can_administer? && admin_confirmed)\n        FULL\n      else\n        scope\n      end"
      "grantScope"
    when :without_admin
      raise unless r[:params]==["scope"] && body=="if scope == ADMIN\n        FULL\n      else\n        scope\n      end"
      "withoutAdmin"
    when :normalize_scope
      raise unless r[:params]==["requested"]
      statements=r[:node].body.body
      raise unless statements.size==2 && statements.first.type==:local_variable_write_node
      branch=statements.last
      ["raise Oauth::Error.invalid_scope","ADMIN","FULL"].each do |expected|
        raise unless Prism::IfNode===branch && branch.statements.body.map(&:slice)==[expected]
        branch=branch.subsequent
      end
      raise unless Prism::ElseNode===branch && branch.statements.body.map(&:slice)==["READ"]
      constants=Prism.parse_file("#{root}/#{r[:path]}").value.statements.body.first.body.body
      raise unless constants.grep(Prism::ConstantWriteNode).select { _1.value.type==:string_node }
        .map(&:name).sort==%i[ADMIN FULL READ]
      "normalizeScope"
    end
    next unless rule
  elsif k.first.end_with?("::ClassMethods")
    next if single
    rule=case body
    when "if user.present?\n        accessable_or_published_books\n      else\n        published\n      end" then "visibleBooks"
    when "user.books.or(published).distinct" then "userBooks"
    when "terms.gsub(/[^\\w\"]/, \" \")" then "filterChars"
    when "terms.scan(/\"[^\"]*\"|\\w+/)\n            .filter_map { |token| token.delete('\"').presence }\n            .map { |token| %(\"\#{token}\") }\n            .join(\" \")" then "quoteWords"
    when "terms = terms.to_s.scrub\n      terms = remove_invalid_search_characters(terms)\n      terms = quote_query_tokens(terms)\n      terms.presence" then "cleanQuery"
    when "joins(\"join leaf_search_index on leaves.id = leaf_search_index.rowid\")\n        .where(\"leaf_search_index match ?\", terms)" then "joinQuery"
    when "if terms = sanitize_query_syntax(terms)\n        with_search_results_for(terms)\n          .select(\n            \"leaves.*\",\n            \"highlight(leaf_search_index, 0, '<mark>', '</mark>') as title_match\",\n            \"snippet(leaf_search_index, 1, '<mark>', '</mark>', '...', 20) as content_match\")\n      else\n        none\n      end" then "runQuery"
    end
    next unless rule
    if keywords.key?(rule)
      next if cut.include?("current")
      raise unless r[:params]==["user: Current.user"]
    else
      raise unless r[:params]==["terms"]
    end
  elsif r[:params]==["user: Current.user"]
    next unless k.first=="::Book::Accessable" && !single && !cut.include?("current")
    raise unless r[:node].parameters.keywords.first.type==:optional_keyword_parameter_node
    raise unless File.read("#{root}/app/models/current.rb").include?("attribute :session, :user") &&
      File.read("#{root}/app/models/book/accessable.rb").include?("has_many :accesses,") &&
      File.read("#{root}/app/models/access.rb").include?("enum :level, %w[ reader editor ]") &&
      File.read("#{root}/app/models/user/role.rb").include?("enum :role, %i[ member administrator ]")
    rule=case body
    when "accesses.find_by(user: user)" then "access"
    when "accesses.exists?(user: user)" then "existsAccess"
    when "access_for(user: user)&.editor? || user&.administrator?"
      "editable" unless cut.include?("access")
    end
    next unless rule
  elsif r[:params].size>1
    next if single || r[:node].parameters.requireds.size!=r[:params].size
    rule=case body
    when "{\n        access_token: access_token.raw_token,\n        token_type: \"Bearer\",\n        expires_in: Oauth::AccessToken::EXPIRES_IN.to_i,\n        refresh_token: refresh_token.raw_token,\n        scope: access_token.scope\n      }"
      next unless r[:params]==%w[access_token refresh_token]
      %w[access_token refresh_token].each do |model|
        src=File.read("#{root}/app/models/oauth/#{model}.rb")
        raise unless src.include?("attr_accessor :raw_token")
        raise if model=="access_token" && !src.include?("EXPIRES_IN = 1.hour")
      end
      raise unless schema.split('create_table "oauth_access_tokens",').fetch(1).split(/^  end/).first.include?('t.string "scope"')
      "response"
    when "code_verifier.is_a?(String) && code_verifier.match?(VERIFIER_FORMAT) &&\n      ActiveSupport::SecurityUtils.secure_compare(challenge_for(code_verifier), code_challenge)"
      "verify" if r[:params]==%w[code_verifier code_challenge] && !cut.include?("challenge")
    when "[ leaf.title, book.title, book.author ].reject(&:blank?).to_sentence(two_words_connector: \" \u00b7 \", words_connector: \" \u00b7 \", last_word_connector: \" \u00b7 \")"
      "title" if r[:params]==%w[leaf book]
    when "if query.present?\n      terms = leaf.matches_for_highlight(query)\n      terms = whole_word_matchers(terms)\n\n      sanitize_content highlight(content, terms, sanitize: false)\n    else\n      content\n    end"
      "display" if r[:params]==%w[leaf content query] && (cut & %w[highlight terms patterns sanitize]).empty?
    end
    next unless rule
  elsif single
    next unless r[:params].one? && r[:node].parameters.requireds.one?
    x=r[:params].first
    next unless body&.match?(/\Aif #{x}\.is_a\?\(String\) && #{x}\.(present\?|start_with\?\(PREFIX\))\s+(?:joins\(:user\)\.merge\(User.active\)\.)?find_by \w+_digest: Oauth::TokenDigester\.digest\(#{x}\)\s+end\z/)
    raise unless File.read("#{root}/#{r[:path]}").include?("class #{k.first.delete_prefix('::')} < ApplicationRecord")
    r[:original_key]=k
    k=r[:key]=[k.first,:singleton,k.last]
    next unless (cut & %w[lookup digest]).empty?
    rule={lookup:{owner:k.first}}
    inputs[rule]="::String?"
    types[rule]="#{k.first}?"
  else
    rule=case body
    when /\Ahead :\w+ (?:unless|if) [^\n]+\z/
      stmts=r[:node].body.body
      test=stmts.first
      raise unless stmts.one? && %i[if_node unless_node].include?(test.type)
      branch=test.statements.body
      raise unless branch.one? && branch.first.slice.match?(/\Ahead :\w+\z/)
      "guardHead"
    when "expires_at < Time.current", /\Astatus == "(pending|approved|denied)"\z/
      table=r[:path].delete_prefix("app/models/").delete_suffix(".rb").tr("/","_")+"s"
      columns=schema.split(%Q(create_table "#{table}",)).fetch(1).split(/^  end/).first
      if body.start_with?("expires_at")
        raise unless columns.include?('t.datetime "expires_at", null: false')
        "expiry"
      else
        raise unless columns.include?('t.string "status", default: "pending", null: false')
        "status"
      end
    when "@users = User.active", "@users = User.active.ordered",
         "@leaves = @book.leaves.active.with_leafables.positioned"
      "relation"
    when "administrator?"
      "administrator" if k.first=="::User::Role" && File.read("#{root}/#{r[:path]}").include?("enum :role, %i[ member administrator ]")
    when "self.slug = title.parameterize", 'title.parameterize.presence || "-"'
      "slugText"
    when /\Aself\.class\.where\(id: id, (redeemed_at|consumed_at): nil(?:, status: "approved")?\)\s*\.update_all\(\1: Time.current\) == 1\z/
      "oneUpdated"
    when "metadata_document? && metadata_expires_at.future?" then "fresh"
    when "rotated? && rotated_at > REPLAY_GRACE.ago" then "grace"
    when "last_polled_at.present? && last_polled_at > Oauth::DeviceGrant::POLLING_INTERVAL.ago" then "fast"
    when "other_positioned_siblings.before(self).last", "other_positioned_siblings.after(self).first"
      "neighbor" if k.first=="::Positionable"
    when "other_positioned_siblings.before(self).count + 1"
      "ordinal" if k.first=="::Positionable"
    when "leaf.edits.before(self).last","leaf.edits.after(self).first"
      "editNeighbor" if k.first=="::Edit"
    when "Account.first" then "firstAccount"
    when "book || edit&.leaf&.book" then "owning" if k.first=="::Leafable"
    when "refresh_token&.client" then "clientOf" if k.first=="::Oauth::AccessToken"
    when "edits.trash.create!(leafable: leafable)" then "trashEdit" if k.first=="::Leaf::Editable"
    when "@rebalance_required = true" then "flagSet"
    when "@rebalance_required" then "flagRead"
    when /\Awith_positioning_lock do.*\n      @rebalance_required = false\z/m
      stmts=r[:node].body.body
      raise unless stmts.size==2 && stmts.last.type==:instance_variable_write_node &&
        stmts.last.value.type==:false_node
      no_exit=lambda do |n|
        raise if %i[return_node break_node next_node redo_node].include?(n.type)
        n.compact_child_nodes.each { no_exit.call(_1) }
      end
      no_exit.call(stmts.first)
      "flagClear"
    when 'SecureRandom.alphanumeric(12).scan(/.{4}/).join("-")' then "joinCode"
    when "update! join_code: generate_join_code" then "resetCode"
    when "update!(trusted_at: Time.current)", "update!(trusted_at: nil)" then "persist"
    when "update_column :last_polled_at, Time.current" then "poll"
    when "self.class.revoke_families(family_id)" then "revokeOne"
    when /\Aif last_used_at.nil\? \|\| last_used_at.before\?\(ACTIVITY_REFRESH_RATE.ago\)\s+update_column :last_used_at, Time.current(?:\s+refresh_token&\.update_column :last_used_at, Time.current)?\s+end\z/
      "recordUse"
    when /\Aself\.class\.where\(id: id, status: "pending"\)\s*\.update_all\(status: "denied", updated_at: Time.current\) == 1\z/
      "deny"
    when "scope == ADMIN","scope == READ" then "scopeTest"
    when "self.class.without_admin(scope)" then "scopeValue"
    when nil then "empty"
    when "nil" then "literal"
    when /\A(?:Current\.)?\w+\.present\?\z/ then "present"
    when /\Aparams(?:\.require\(:\w+\))?\.permit\(:\w+(?:,\s*:\w+)*\)\z/ then "permit"
    when /\A@\w+ = (Book|User)\.new\z/ then $1.downcase
    when /\A@\w+ = (Book\.accessable_or_published|User\.active|Oauth::Client|(?:@book|Current\.user)\.leaves\.active)\.find(?:\(params\[:\w+\]\)| params\[:\w+\])\z/
      {"Book"=>"book","User"=>"user","Oauth::Client"=>"client","@book"=>"leaf","Current"=>"leaf"}.fetch($1.split(".").first)
    end
    unless r[:params].empty?
      next unless r[:node].parameters.requireds.one?
      arg=r[:params].first
      rule=case body
      when "code_challenge.is_a?(String) && code_challenge.match?(CHALLENGE_FORMAT)" then "validCode" if arg=="code_challenge"
      when "Base64.urlsafe_encode64(Digest::SHA256.digest(code_verifier), padding: false)" then "challenge" if arg=="code_verifier"
      when "if terms = self.class.sanitize_query_syntax(terms)\n      content = Leaf.with_search_results_for(terms)\n        .where(id: id)\n        .pick(Arel.sql(\"highlight(leaf_search_index, 1, '<mark>', '</mark>')\"))\n\n      content ? unique_matching_terms(content) : []\n    else\n      []\n    end"
        "highlight" if arg=="terms" && !cut.include?("terms")
      when %q{terms = content.scan(/<mark>(.*?)<\/mark>/).flatten.uniq}+"\n      terms.sort_by(&:length).reverse"
        "terms" if arg=="content"
      when "return if #{arg}.blank?\n    pluralize number_with_delimiter(#{arg}.split.size), \"word\"" then "formatWords"
      when "sanitize #{arg}, scrubber: HtmlScrubber.new",
           "sanitize(#{arg}, tags: %w[mark], attributes: [])" then "sanitize"
      when "CGI.unescapeHTML strip_tags(#{arg}.to_s)" then "plain"
      when 'path.split("/").include?("..") || path.match?(/%2e|%2f/i)'
        "traversal" if arg=="path"
      when 'terms.map { |term| /\b#{Regexp.escape(term)}\b/ }'
        "patterns" if arg=="terms"
      when /\Areturn false if path\.blank\? \|\| traversal\?\(path\)\s+path == path_prefix \|\| path\.start_with\?\("#\{path_prefix\}\/"\)\z/
        "pathCheck" if arg=="path" && !cut.include?("traversal")
      when "#{arg}.to_s.downcase" then "transform"
      when "if user.can_administer?\n      \"editor\"\n    else\n      accesses.detect { it.user_id == user.id }&.level || \"none\"\n    end"
        "role" if arg=="user" && k.first=="::Book::Accessable" && !cut.include?("administrator")
      when "can_administer? || editor_book_ids.include?(book.id)" then "editor" if arg=="book"
      when "@authenticated_by = method.to_s.inquiry" then "setInquiry" if arg=="method"
      when "self.client == #{arg}" then "compare"
      when "OpenSSL::HMAC.hexdigest(\"SHA256\", pepper, #{arg})" then "digest"
      end
      next unless rule
    end
  end
  init=k.last==:initialize
  next unless init || (rule && !cut.include?(rule))
  type=init ? "void" : types.fetch(rule)
  private_member=init||v==:private
  evidence[k]=[rule,types[rule],private_member,body,Array(inputs[rule])]
  formal=keywords.key?(rule) ? "?user: #{inputs[rule]}" : evidence[k][4].join(", ")
  formal="?::String" if rule=="accessHead"
  formal="::String?, user: ::User, admin_confirmed: bool" if rule=="grantScope"
  formal="::User, ?admin_confirmed: bool" if rule=="approve"
  formal="::Leaf, ?hotkey: bool, ?for_edit: bool" if rule=="navigation"
  formal=factoryKeys[rule].zip(inputs[rule]).map { |n,t| "#{n}: #{t}" }.join(", ") if factory
  type="(#{type})" if type.include?(" | ")
  rbs<<"#{kind} #{k.first}\n  #{private_member ? 'private ' : ''}def #{single ? 'self.' : ''}#{k.last}: (#{formal}) -> #{type}\nend\n"
end
if evidence.values.any? { _1.first.is_a?(Hash) }
  raise unless evidence.fetch(["::Oauth::TokenDigester",:instance,:digest]).first=="digest" &&
    File.read("#{root}/app/models/oauth/token_digester.rb").include?("  extend self\n")
end
File.write("#{out}/candidate.rbs",rbs)
members={}
shapes={}
RBS::Parser.parse_signature(File.read("#{out}/candidate.rbs")).last.each do |d|
  d.members.each do |m|
    k=[d.name.to_s,m.kind,m.name.to_sym]
    raise unless !members.key?(k) && m.overloads.one? && (m.visibility==:private)==evidence.fetch(k)[2]
    sig=m.overloads.first.method_type
    args=sig.type.required_positionals.map { _1.type.to_s }
    if evidence[k].first=="accessHead"
      raise unless args.empty? && sig.type.optional_positionals.one?
      args=[sig.type.optional_positionals.first.type.to_s]
      syntax="?#{args.first}"
      shapes[k]="?positional"
    elsif names=factoryKeys[evidence[k].first]
      raise unless args.empty?
      pairs=sig.type.required_keywords.map { |n,t| [n.to_s,t.type.to_s] } +
        sig.type.optional_keywords.map { |n,t| ["?#{n}",t.type.to_s] }
      raise unless pairs.map(&:first)==names
      shapes[k]=names.join(",")
      args=pairs.map(&:last)
      syntax=pairs.map { |n,t| "#{n}: #{t}" }.join(", ")
    elsif evidence[k].first=="grantScope"
      req=sig.type.required_keywords
      raise unless args.size==1 && req.keys==[:user,:admin_confirmed]
      shapes[k]=req.keys.join(",")
      syntax=(args+req.map { |name,param| "#{name}: #{param.type}" }).join(", ")
      args+=req.values.map { _1.type.to_s }
    elsif %w[navigation approve].include?(evidence[k].first)
      opts=sig.type.optional_keywords
      raise unless args.size==1 && opts.keys==(evidence[k].first=="approve" ? [:admin_confirmed] : [:hotkey,:for_edit])
      shapes[k]=opts.keys.map { "?#{_1}" }.join(",")
      syntax=(args+opts.map { |name,param| "?#{name}: #{param.type}" }).join(", ")
      args+=opts.values.map { _1.type.to_s }
    elsif keywords.key?(evidence[k].first)
      raise unless args.empty? && sig.type.optional_keywords.keys==[:user]
      args=[sig.type.optional_keywords.fetch(:user).type.to_s]
      shapes[k]="?user"
      syntax="?user: #{args.first}"
    else
      syntax=args.join(", ")
    end
    rendered=sig.type.return_type.to_s
    rendered="(#{rendered})" if RBS::Types::Union===sig.type.return_type
    raise unless sig.to_s=="(#{syntax}) -> #{rendered}"
    raise unless args==evidence[k][4]
    members[k]=args+[sig.type.return_type.to_s]
  end
end
groups=rows.map do |r|
  k=r[:key]
  init=k.last==:initialize && k[1]==:instance
  decoded=members.delete(k)
  raise if init && decoded && decoded!=["void"]
  slots=(0..r[:params].length).map do |i|
    {id:JSON.generate([r[:original_key]||k,*r.values_at(:path,:sha,:site),i]),
      derived:(i==r[:params].size ? evidence.dig(k,1) : evidence.dig(k,4,i)),decoded:init ? nil : decoded&.at(i)}
  end
  {templates:(decoded && r[:templates]) || {},flow:(decoded && r[:flow]) || [],formats:(decoded && r[:formats]) || [],paths:(decoded && r[:paths]) || [],keyword:shapes[k],rule:evidence[k]&.first,key:JSON.generate(k),slots:slots,initializer:init,declared:!!decoded,evidence:evidence[k]}
end
raise unless members.empty?
file="#{out}/whole.json"
File.write(file,JSON.pretty_generate(groups))
src=File.read("#{__dir__}/WholeLedger.lean")
src.sub!("groups.length == 769 && ids.length == 1143","groups.length == 523 && ids.length == 789") or raise
File.write("#{out}/WB.lean",src)
log,ok=Open3.capture2e("lean","--run","#{out}/WB.lean",file)
raise log unless ok.success? && JSON.parse(log.lines.last)==groups.select{_1[:declared]}.map{_1[:key]}
p [groups.size,groups.sum{_1[:slots].length},evidence.values.map(&:first).tally]
checker=File.read("#{__dir__}/WBRule.lean.in")
src.sub!("def main",checker+"\ndef main") or raise
src.sub!("  let ids :=",<<~LEAN.gsub(/^/,"  ")+"  let ids :=") or raise
  let rows ← IO.ofExcept (fromJson? (α := List WBRule.Row) (← IO.ofExcept (Json.parse (← IO.FS.readFile file))))
  let forms ← IO.ofExcept (fromJson? (α := List WBRule.Form) (← IO.ofExcept (Json.parse (← IO.FS.readFile file))))
  let paths ← IO.ofExcept (fromJson? (α := List WBRule.Paths) (← IO.ofExcept (Json.parse (← IO.FS.readFile file))))
  let flows ← IO.ofExcept (fromJson? (α := List WBRule.Flow) (← IO.ofExcept (Json.parse (← IO.FS.readFile file))))
  unless flows.all WBRule.flowCheck do throw (IO.userError "rule mismatch")
  unless paths.all WBRule.formatCheck do throw (IO.userError "rule mismatch")
  unless paths.all WBRule.completePaths do throw (IO.userError "rule mismatch")
  unless forms.all WBRule.shape do throw (IO.userError "rule mismatch")
  unless rows.all WBRule.check && WBRule.closed rows && WBRule.linkedRows rows do throw (IO.userError "rule mismatch")
LEAN
File.write("#{out}/Checked.lean",src)
system("lean","--run","#{out}/Checked.lean",file,exception:true)
if cut.empty?
  mutations=[
    ->(xs){xs.find{|x|x[:rule]=="demoLinks"}[:slots].last[:decoded]="true"},
    ->(xs){xs.find{|x|x[:rule]=="demoPages"}[:flow].pop},
    ->(xs){xs.find{|x|x[:rule]=="deviceShow"}[:flow].pop},
    ->(xs){xs.find{|x|x[:rule]=="bookUpdate"}[:flow].pop},
    ->(xs){xs.find{|x|x[:rule]=="bookErrors"}[:key]="wrong"},
    ->(xs){xs.find{|x|x[:rule]=="destroyView"}[:formats].shift},
    ->(xs){xs.find{|x|x[:rule]=="bareThree"}[:formats].pop},
    ->(xs){xs.find{|x|x[:rule]=="redirectBare"}[:slots].last.merge!(derived:"::Integer",decoded:"::Integer")},
    ->(xs){xs.find{|x|x[:rule]=="rescueRedirect"}[:paths].pop},
    ->(xs){xs.find{|x|x[:rule]=="splitStatus"}[:paths].reverse!},
    ->(xs){xs.find{|x|x[:rule]=="accessHead"}[:keyword]=nil},
    ->(xs){xs.find{|x|x[:rule]=="redirectStatus"}[:slots].last.merge!(derived:"::String",decoded:"::String")},
    ->(xs){xs.find{|x|x[:rule]=="grantScope"}[:keyword]="user,?admin_confirmed"},
    ->(xs){xs.find{|x|x[:rule]=="recordUse"}[:slots].last.merge!(derived:"bool",decoded:"bool")},
    ->(xs){xs.find{|x|x[:rule]=="approve"}[:keyword]="admin_confirmed"},
    ->(xs){xs.find{|x|x[:rule]=="flagRead"}[:slots].last.merge!(derived:"bool",decoded:"bool")},
    ->(xs){xs.find{|x|x[:rule]=="neighbor"}[:slots].last.merge!(derived:"::Leaf",decoded:"::Leaf")},
    ->(xs){xs.find{|x|x[:rule]=="ids"}[:key]="wrong"},
    ->(xs){xs.find{|x|x[:key].include?("rotated?")}[:key]="wrong"},
    ->(xs){xs.find{|x|x[:rule]=="makeAccess"}[:keyword].delete!("?")},
    ->(xs){xs.find{|x|x[:rule]=="makeRefresh"}[:slots].last.merge!(derived:"::String",decoded:"::String")},
    ->(xs){xs.find{|x|x[:rule]=="generator"}[:key]="wrong"},
    ->(xs){xs.find{|x|x[:rule]=="navigation"}[:keyword]="?for_edit,?hotkey"},
    ->(xs){xs.find{|x|x[:rule]=="quoteWords"}[:key]="wrong"},
    ->(xs){xs.find{|x|x[:rule]=="userBooks"}[:keyword]=nil},
    ->(xs){xs.find{|x|x[:rule]=="editable"}[:keyword]="user"},
    ->(xs){xs.find{|x|x[:rule]=="editable"}[:slots].last.merge!(derived:"bool",decoded:"bool")},
    ->(xs){s=xs.find{|x|x[:rule]=="response"}[:slots].last;t=s[:derived].sub("::String?", "::String");s.merge!(decoded:t,derived:t)},
    ->(xs){xs.find{|x|x[:rule]=="title"}[:slots][0,2]=xs.find{|x|x[:rule]=="title"}[:slots].first(2).reverse},
    ->(xs){xs.find{|x|x[:rule]=="display"}[:slots].last.merge!(derived:"::String",decoded:"::String")},
    ->(xs){xs.find{|x|x[:rule]=="terms"}[:key]="wrong"},
    ->(xs){xs.find{|x|x[:rule]=="formatWords"}[:slots].last.merge!(decoded:"::String",derived:"::String")},
    ->(xs){xs.find{|x|x[:rule]=="guardHead"}[:slots].first.merge!(derived:"true",decoded:"true")},
    ->(xs){xs.find{|x|x[:rule]=="digest"}[:key]="wrong"},
    ->(xs){d=xs.find{|x|x[:rule]=="digest"};d.merge!(declared:false,rule:nil);d[:slots].each{|s|s.merge!(derived:nil,decoded:nil)}},
    ->(xs){xs.find{|x|x[:rule].is_a?(Hash)}[:rule][:lookup][:owner]="::Book"},
    ->(xs){xs.find{|x|x[:rule]=="compare"}[:slots].first.merge!(derived:"::Oauth::Client",decoded:"::Oauth::Client")},
    ->(xs){xs.pop},
    ->(xs){xs.first[:slots].first[:decoded]="bool"},
    ->(xs){xs.find{|x|x[:rule]=="book"}[:rule]="user"},
    ->(xs){xs.find{|x|x[:rule]=="permit"}[:slots].first.merge!(derived:"bool",decoded:"bool")}
  ]
  # Compile the same checker once for all negative controls.
  batch=src.sub("def main (args", "def verifyFile (args")
  batch << <<~'LEAN'
    def main (files : List String) : IO Unit := do
      for file in files do
        let rejected ← try
          verifyFile [file]
          pure false
        catch e =>
          if e.toString == "rule mismatch" || e.toString == "invalid cohort or mismatched signature" then
            pure true
          else throw e
        unless rejected do throw (IO.userError ("accepted: " ++ file))
      IO.println files.length
  LEAN
  File.write("#{out}/Batch.lean",batch)
  files=mutations.each_with_index.map do |change,i|
    copy=JSON.parse(File.read(file),symbolize_names:true)
    change.call(copy)
    bad="#{out}/mutant#{i}.json"
    File.write(bad,JSON.generate(copy))
    bad
  end
  log,status=Open3.capture2e("lean","--run","#{out}/Batch.lean",*files)
  raise log unless status.success? && log.lines.last.strip==files.size.to_s
  puts "#{files.size} rejected"
end
