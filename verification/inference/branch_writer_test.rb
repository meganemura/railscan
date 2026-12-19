require_relative "branch_writer"
require "active_model"

class Entry
  include ActiveModel::Validations
  attr_reader :handle
end
src = <<~SRC
  def handle=(candidate)
    if (found = candidate == "known" || candidate == 42)
      @handle = candidate
    else
      errors.add(:handle, "unknown")
    end
  end
SRC
Entry.class_eval(src)
boot = [ActiveModel::VERSION::STRING,Entry.instance_method(:errors).owner.name,
  ActiveModel::Errors.instance_method(:add).source_location]
owner = "::Entry"
def parse(src)
  ast = Prism.parse(src)
  raise unless ast.success?
  ast.value.statements.body.first
end
def ledger(fn,owner,boot)
  tail = fn.body.body.last.subsequent.statements.body.last
  key = [owner,Digest::SHA256.hexdigest(fn.slice),boot,tail.location.start_offset,tail.location.end_offset,tail.name]
  {key=>{targets:["::ActiveModel::Errors#add"],complete:true,contract:"standard non-strict errors.add",result:"::ActiveModel::Error"}}
end
fn = parse(src)
sites = ledger(fn,owner,boot)
row = BranchWriter.derive(fn,owner,boot,sites)
raise unless row.fetch(:signature) == "[Input] (Input candidate) -> (Input | ::ActiveModel::Error)"
p row
raise if BranchWriter.derive(fn,owner,boot,sites.transform_values { _1.merge(complete:false) })
raise if BranchWriter.derive(fn,owner,boot.reverse,sites)
["candidate = 1","candidate ||= 1","candidate, x = [2,3]","@handle = 42","return 1"].each do |prefix|
  changed = parse(src.sub("  if","  #{prefix}\n  if"))
  raise prefix if BranchWriter.derive(changed,owner,boot,ledger(changed,owner,boot))
end
entry = Entry.new
raise unless (entry.handle = "missing") == "missing" && entry.handle.nil?
raise unless ActiveModel::Error === entry.public_send(:handle=,"missing")
raise unless entry.public_send(:handle=,"known") == "known" && entry.handle == "known"
index = row.slice(:boot,:owner,:source,:field).merge(writes_complete:true,calls_complete:true,
  writes:[src.index("@handle")],entries:%w[web import],calls:{})
index[:calls]["web"] = {boot:,type:"::String",target:[owner,:handle=],proof:"scalar form"}
index[:calls]["import"] = {boot:,type:"::Integer",target:[owner,:handle=],proof:"numeric import"}
raise unless BranchWriter.storage(row,index).fetch(:type) == "(::Integer | ::String | nil)"
[index.merge(calls_complete:false),index.merge(writes_complete:false),index.merge(entries:["web"]),
 index.merge(writes:[]),index.merge(calls:index[:calls].except("import"))].each do |invalid|
  raise if BranchWriter.storage(row,invalid)
end
raise unless entry.public_send(:handle=,42) == 42 && entry.handle == 42

guarded = src.sub(/if \(found = .*\)/,"if ::String === candidate")
core = {type:"::String",boot:,owner:"Module",standard:true,id:RUBY_DESCRIPTION}
derive_guard = lambda do |source,witness|
  method = parse(source)
  result = BranchWriter.derive(method,owner,boot,ledger(method,owner,boot)) or next
  proof = BranchWriter.guard(method,result,witness) or next
  inputs = result.slice(:boot,:owner,:source,:field).merge(writes_complete:true,calls_complete:false,
    writes:[source.index("@handle")],guard:proof)
  BranchWriter.storage(result,inputs)
end
raise unless derive_guard.call(guarded,core).fetch(:type) == "(::String | nil)"
[core.merge(standard:false),core.merge(owner:"Custom"),core.merge(type:"::Symbol"),core.merge(boot:[])].each do |bad|
  raise if derive_guard.call(guarded,bad)
end
["String === candidate","::String === other","::String === candidate || extra","candidate.is_a?(String)"].each do |test|
  raise if derive_guard.call(guarded.sub("::String === candidate",test),core)
end
File.write(ARGV.first,"class Entry\n  def handle=: #{row[:signature]}\nend\n") if ARGV.first
