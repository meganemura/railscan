require_relative "branch_reader"
require "tmpdir"

Dir.mktmpdir do |dir|
  path = File.join(dir,"account.rb")
  src = <<~SRC
    class Account
      attr_reader :label
      def label=(arg)
        if arg
          @label = arg
        else
          errors.add(:label, "missing")
        end
      end
    end
  SRC
  File.write(path,src)
  load path
  digest = Digest::SHA256.hexdigest(src)
  target = "::ActiveModel::Errors#add"
  call = {"site"=>[path,digest,{"line"=>7,"column"=>6},{"line"=>7,"column"=>src.lines[6].chomp.bytesize},"add"],
    "candidates"=>[target],"dependencies"=>["body:#{target}"],"hold"=>[]}
  ledger = {"boot"=>"a","rows"=>[call]}
  entry = {"active"=>true,"id"=>"normal-add","signatures"=>["(untyped, untyped) -> ::ActiveModel::Error"]}
  contracts = {"boot"=>"a","methods"=>{target=>entry}}
  row = BranchLedger.derive(src,path,"a",ledger,contracts).fetch(0)
  index = row.slice(:boot,:owner,:source,:field).merge(writes_complete:true,calls_complete:true,
    writes:[src.index("@label")],entries:["web"],calls:{"web"=>{boot:"a",type:"::String",
      target:["::Account",:label=],proof:"form"}})
  read = -> { BranchReader.derive(Account,path,row,index,"a") }
  raise unless read.call.fetch(:signature) == "() -> (::String | nil)"
  object = Account.new
  raise unless object.label.nil?
  object.label = "web"
  raise unless object.label == "web"
  index[:calls_complete] = false
  raise if read.call
  index[:calls_complete] = true
  File.write(path,src+"\n")
  raise if read.call
  File.write(path,src)
  raise unless read.call
  Account.class_eval { def label = 42 }
  raise if read.call
end
