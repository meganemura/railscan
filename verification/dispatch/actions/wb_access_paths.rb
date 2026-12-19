require "digest"
require "json"
require "prism"
require "rbs"
require "fileutils"

root,full,base,out = ARGV
raise if File.exist?(out)
boot = Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot == "b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
files = JSON.parse(File.read(full+"/facts.json")).dig("inputs","files")
edges = Hash.new { |h,k| h[k] = [] }
files.each do |path,id|
  next unless path.start_with?("app/") && path.end_with?(".rb")
  raise path unless Digest::SHA256.file(root+"/"+path).hexdigest == id
  tree = Prism.parse_file(root+"/"+path)
  raise unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode === n && %i[update_access update_with_access given_ids update_accesses render_errors].include?(n.name)
      next if n.name == :render_errors && path != "app/controllers/books_controller.rb"
      edges[n.name] << [path,n.location.start_line,n.receiver&.slice,id]
    end
    false
  end
end
expected = {update_access:[51,77,12,106],update_with_access:[60],given_ids:[60,60],update_accesses:[27,55],render_errors:[34,64]}
raise edges.inspect unless edges.transform_values { _1.map { |v| v[1] }.sort } == expected.transform_values(&:sort)
pairs = [false,true].repeated_permutation(2).map do |e,r|
  [e,r,e != r ? "reject" : e ? "both after successful update" : "no forwarding, possible resync"]
end
blocked = ENV.fetch("REVOKE","").split
blocked << "concern" unless File.read(base+"/book/accessable.rbs").lines.grep(/^  def update_access: /).map { _1.chomp.split(" -> ").last } == ["::Integer"]
blocked << "params" unless File.read(base+"/books_controller.rbs").lines.grep(/^  private def book_params: /).map { _1.chomp.split(" -> ").last } == ["::ActionController::Parameters"]
inputs = {}
ledger = []
FileUtils.cp_r(base,out)
def project(base,out,stem,plan,inputs,ledger,blocked)
  src = File.read("#{base}/#{stem}.rbs")
  inputs[stem] = Digest::SHA256.hexdigest(src)
  plan.each do |name,changes|
    rows = src.lines.select { _1.match?(/^  (private )?def #{name}: /) }
    raise name unless rows.one?
    newrow = rows.first.dup
    changes.each do |old,type,deps|
      missing = (deps+["closed"]) & blocked
      ledger << [stem,name,old,type,deps,missing]
      next unless missing.empty?
      newrow.sub!(old,type) or raise old
    end
    src.sub!(rows.first,newrow)
  end
  RBS::Parser.parse_signature(src)
  File.write("#{out}/#{stem}.rbs",src)
end
book = [["untyped book","::Book book",%w[scalar create]]]
ids = "::Array[::Integer]"
normal = %w[conversion user]
controller = {
 "render_errors"=>book,
 "update_accesses"=>book+[[" -> untyped\n"," -> ::Integer\n",%w[scalar create concern]]],
 "given_ids"=>[["untyped key","::Symbol key",[]],[" -> untyped\n"," -> #{ids}?\n",normal]]
}
model = {"update_with_access"=>[["untyped attributes","::ActionController::Parameters attributes",%w[params]]],"update_access"=>[]}
%w[editors readers].each do |kw|
  model["update_with_access"] << ["#{kw}: untyped","#{kw}: #{ids}?",normal+%w[outer]]
  model["update_access"] << ["#{kw}: untyped","#{kw}: #{ids}",normal+%w[paired pluck seed]+[kw]]
end
project(base,out,"books_controller",controller,inputs,ledger,blocked)
project(base,out,"book/accessable",model,inputs,ledger,blocked)
if ENV["PARAMETERS_API"] && (blocked & %w[params closed]).empty?
  path = out+"/book.rbs"
  src = File.read(path)
  inputs["book"] = Digest::SHA256.hexdigest(src)
  rows = src.lines
  start = rows.index { _1.start_with?("interface ::Book::_Record") } or raise
  offset = rows.drop(start).take_while { _1.strip != "end" }.index { _1.strip == "| (::Hash[::String, untyped] attributes) -> bool" } or raise
  raise unless rows[start+offset-2].start_with?("  def update: ")
  result = ENV["PARAMETERS_API"] == "nullable" ? "bool?" : "bool"
  rows.insert(start+offset+1,"            | (::ActionController::Parameters attributes) -> #{result}\n")
  RBS::Parser.parse_signature(rows.join)
  File.write(path,rows.join)
  ledger << ["Book::_Record#update","research axiom: permitted assignable Parameters, normal return #{result}"]
end
File.write(out+".json",JSON.pretty_generate({boot:,inputs:,ledger:,edges:,pairs:,blocked:,verified:false,rename:false,
  assumes:{closed:"frozen app dispatch, no external calls or argument mutation",scalar:"route id single, successful find returns Book",
    create:"Book.new receives non-array",concern:"Book::Accessable#update_access returns Integer",
    user:"create/update authenticated persisted Current.user.id Integer on normal return",
    params:"normal uploaded_files_only returns Parameters", conversion:"normal to_i returns Integer, standard Array/map",
    paired:"nil mismatch rejected; forward only if editors truthy",pluck:"non-null integer access user_id",seed:"demo persisted user"}}))
