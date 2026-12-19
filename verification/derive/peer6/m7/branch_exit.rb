require_relative "forward_catalog"
app,root,out,ledger,authored = ARGV
rows = JSON.parse(pin("#{root}/view.json","0b8b6061f5509d1cb710b4c7e9469bfa8ab8438a97b55927dabe7be6129ba7c7"))
def read_code(app,name,sha,klass,method)
  path = File.expand_path("app/helpers/#{name}.rb",app)
  pin(path,sha)
  require path
  ref = Object.const_get(klass).public_instance_method(method)
  raise unless ref.owner.name==klass && ref.source_location.first==path
  raw = RubyVM::InstructionSequence.of(ref).to_a
  raise unless raw[9]==:method && raw[12].empty?
  [raw[10],raw[11],raw.last.reject{|x|Integer===x || %i[RUBY_EVENT_LINE RUBY_EVENT_CALL RUBY_EVENT_RETURN].include?(x)}]
end
def send_op(name,argc=0,flag=16)
  [:opt_send_without_block,{mid:name,flag:flag,orig_argc:argc}]
end
def signature(rows,key)
  ts = rows.select{|r|r["key"]==key}.map{|r|r["provider"]}.uniq
  raise unless ts.one?
  RBS::Parser.parse_method_type(ts.first).type
end
def domain(t)
  case t.to_s
  when "bool" then %w[yes no]
  when "::String?" then %w[text absent]
  else raise t.to_s
  end
end
def src(i) = {source:{idx:i}}
def join(ins)
  locals,params,body = ins
  label = body[-2]
  return unless Symbol===label && label.to_s.match?(/\Alabel_\d+\z/)
  jump = [[:dup],[:branchunless,label],[:pop]]
  exact = [[:putself],send_op(:signed_in?,0,20),*jump,[:putself],send_op(:read_only_token?,0,20),
           [:opt_not,{mid: :!,flag:16,orig_argc:0}],*jump,[:opt_getconstant_path,[:Current]],
           send_op(:user),[:getlocal_WC_0,3],send_op(:editor_of?,1),label,[:leave]]
  return unless locals==[:book] && params=={lead_num:1} && body==exact
  {both:{test:src(0),rest:{both:{test:src(1),rest:src(2)}}}}
end
def passthrough(ins)
  locals,params,body = ins
  label = body[-3]
  return unless Symbol===label && label.to_s.match?(/\Alabel_\d+\z/)
  exact = [[:getlocal_WC_0,4],send_op(:present?),[:branchunless,label],[:getlocal_WC_0,6],
           [:getlocal_WC_0,4],send_op(:matches_for_highlight,1),[:setlocal_WC_0,3],
           [:putself],[:getlocal_WC_0,3],send_op(:whole_word_matchers,1,20),[:setlocal_WC_0,3],
           [:putself],[:putself],[:getlocal_WC_0,5],[:getlocal_WC_0,3],[:putobject,false],
           [:opt_send_without_block,{mid: :highlight,flag:36,kw_arg:[:sanitize],orig_argc:2}],
           send_op(:sanitize_content,1,20),[:leave],label,[:getlocal_WC_0,5],[:leave]]
  return unless locals==%i[leaf content query terms] && params=={lead_num:3} && body==exact
  {choice:{left:src(0),right:src(1)}}
end
a = read_code(app,"books_helper","32e1f733cf0590c4cfa54ceafd7b797e859924c51396b1949bae5c11713b150f","BooksHelper",:can_edit?)
b = read_code(app,"searches_helper","78575b595015422656676533350bd3ea91badb8d854743381fb9a1d194331a4d","SearchesHelper",:highlight_searched_content)
raise unless join(a) && passthrough(b)
raise if join([*a.take(2),a.last.each_with_index.map{|x,i|i==3 ? [:branchunless,:label_1] : x}])
raise if passthrough([*b.take(2),b.last.take(6)+[[:setlocal_WC_0,5]]+b.last.drop(7)])
book = signature(rows,"::BooksHelper#can_edit?")
search = signature(rows,"::SearchesHelper#highlight_searched_content")
signed = domain(signature(rows,"::ApplicationController::HelperMethods#signed_in?").return_type)
sanitize = domain(signature(rows,"::PagesHelper#sanitize_content").return_type)
param = search.required_positionals.fetch(1)
raise unless param.name==:content
slots = JSON.parse(pin(ledger,"b831ff4031ef0db369d221b00673c398f9aa9ad4439e1bd6fd2526f0858cef3b"))
pin("#{authored}/certificate.json","fd35469aa8f2288c8de359d608af4d2543a5bc7375ace425187f40037bacb585")
builder,names = builder(authored)
deps = {}
def read_slot(slots,deps,owner,name,slot,actual)
  rs = slots.select{|r|r["key"]==[owner,"false",name,slot]}
  raise unless rs.one? && rs.first["decoded"]==actual.to_s && %w[fill same corrected].include?(rs.first["status"])
  deps[rs.first.fetch("line")] = rs.first.fetch("key")
end
editor = builder.build_instance(names.fetch("::User")).methods.fetch(:editor_of?)
raise unless bound(editor,"::User") && editor.method_types.one?
t = editor.method_types.first.type
raise unless t.required_positionals.one? && t.required_positionals.first.type.to_s==book.required_positionals.fetch(0).type.to_s
read_slot(slots,deps,"::User","editor_of?","book",t.required_positionals.first.type)
read_slot(slots,deps,"::User","editor_of?","return",t.return_type)
read_slot(slots,deps,"::ApplicationController::HelperMethods","signed_in?","return","bool")
read_slot(slots,deps,"::PagesHelper","sanitize_content","return","::String?")
read_slot(slots,deps,"::SearchesHelper","highlight_searched_content","content",param.type)
x = {expr:join(a),env:[signed,%w[yes no],domain(t.return_type)],allowed:domain(book.return_type)}
y = {expr:passthrough(b),env:[sanitize,domain(param.type)],allowed:domain(search.return_type)}
samples = [x,y,x.merge(env:[signed+["absent"],*x[:env].drop(1)]),x.merge(env:x[:env].take(2)),
           y.merge(allowed:["text"]),y.merge(env:[sanitize,["other"]])]
Dir.mkdir(out)
File.write("#{out}/deps.json",JSON.generate(deps))
File.write("#{out}/code.json",JSON.generate([a,b]))
file = "#{out}/cases.json"
File.write(file,JSON.generate(samples))
log,ok = Open3.capture2e("lean","--run","#{__dir__}/BranchExit.lean",file)
puts log
raise unless ok.success? && JSON.parse(log.lines.last)==[true,true,false,false,false,false]
