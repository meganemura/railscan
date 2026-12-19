require_relative "wb_expect_single"
require "json"
root,rails,patch,left,right,out=ARGV
ENV["EXPECT_SINGLE"]=rails+"/strong_parameters.rb"
ExpectSingle.validate!(root)
pins={
  root+"/app/controllers/accounts/custom_styles_controller.rb"=>"8a18b98e0873d018f9ee6d66285082cba768725f5c80cb3d05a17075f0040362",
  rails+"/attribute_assignment.rb"=>"2ff5b1099a71e8232ebb8a5dcba7da06fbcbbd450f65faf0c2d2984f5032adb3",
  rails+"/forbidden_attributes_protection.rb"=>"8a14fa4f74bbf7b39431d7ca41234da8ed719485933b9e918daf235697269d02",
  rails+"/persistence.rb"=>"160a406910c707f2bf9daf77882a4d1c5bf3b395249a4f8bc678611cfcf7fc05",
  patch+"/account.rbs"=>"3fcb63a3c45e569d8b3595d4bde944460fe9457306c9fe0607f86ede2f956ba6"}
pins.each{|path,h|raise path unless Digest::SHA256.file(path).hexdigest==h}
writers=JSON.parse(File.read(patch+".writers.json"))
raise unless writers.dig("rows","Account","result")=="true?"
reports=[left,right].map{|p|JSON.parse(File.read(p)).fetch("files")}
hold=ENV.fetch("HOLD","").split(",")
rows=[["custom_styles",8,"account_params"],["outside_app_policies",5,"expect"]].map do |stem,line,argument|
  path="app/controllers/accounts/"+stem+"_controller.rb"
  spans=reports.map do |files|
    calls=files.find{|f|f["path"]==path}.fetch("calls").select{|c|c["start"]["line"]==line}
    writer=calls.select{|c|c["method_name"]=="update!"}
    args=calls.select{|c|c["method_name"]==argument}
    raise unless writer.one? && args.one?
    w=writer.first
    raise unless w["kind"]=="no_method" && w["receiver_type"]=="(::Account | nil)"
    a=args.first
    raise unless a["kind"]=="typed" && a["return_type"]=="::ActionController::Parameters"
    raise unless a["start"]["column"]>w["start"]["column"] && a["end"]["column"]<w["end"]["column"]
    [w["start"],w["end"],a["start"],a["end"],a["method_decls"]]
  end
  raise unless spans.uniq.one?
  deps=%w[receiver lookup ordinary_nil]+writers["rows"]["Account"]["deps"]+[argument]
  {path:path,span:spans.first,deps:deps,missing:deps&hold,
   normal:(deps.intersect?(hold) ? nil : {receiver:"::Account",method:"update!",result:"true?"}),
   exits:["argument raises before dispatch","nil after argument evaluation: NoMethodError","writer raises"],
   preserve:"Ruby::NoMethod",rename:false}
end
raise unless (hold-rows.flat_map{|r|r[:deps]}).empty?
p rows.map{|r|r[:normal]&.fetch(:result)}
File.write(out,JSON.pretty_generate({rows:rows,pins:pins,inputs:[left,right,patch+".writers.json"].map{|p|Digest::SHA256.file(p).hexdigest},
  assumes:["ordinary callback and dispatch","normal permitted argument, unchanged until assignment","stable transaction contract"],
  verified:false}))
