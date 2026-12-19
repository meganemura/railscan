require "digest"
require "json"
module BlobState
  PINS={
    "model.rb"=>"c0e561045af3d6c83d2d21636395480735bc5da508ae1ef0ac24fb7fd1a8f6fc",
    "one.rb"=>"479d699e718e5d86161f2f074f14633239b6bd24e65d9da1f45d127fa933c421",
    "create_one.rb"=>"add82ce34e22a79401d2d00d81c6f712aa6805810aa5070a44d0ecc8b15e7716",
    "delete_one.rb"=>"235eacd626d35a0181f7b32e80a6a58b03d40f221e1a2227f45823e99b78c7c6"
  }
  SCHEMA="2477db73b5890ce2ff046f87e1c0bf62a1c9079fc3d90ce1df0fdbf4178d3408"
  def self.paths(row,hold)
    owner=row.fetch("owner")
    local=["#{owner}.same_attachment","#{owner}.clean_target"]
    persisted=local+%w[enforced_fk consistent_snapshot unrestricted_lookup]
    created=local+%w[normal_create blob_constructor retained_assignment]
    states={"loaded"=>persisted,"pending_reuse"=>persisted+%w[existing_match],
      "pending_new"=>created,"pending_delete"=>%w[delete_change],"unknown"=>[]}
    states.map do |state,needs|
      deps=row.fetch("deps")+needs
      result=if row.fetch("conditional").nil? || row.fetch("deps").intersect?(hold)
        "untyped"
      elsif state=="unknown" || needs.intersect?(hold)
        "::ActiveStorage::Blob?"
      elsif state=="pending_delete"
        "unreachable_true_arm"
      else
        "::ActiveStorage::Blob"
      end
      {state:,deps:,result:}
    end
  end
end
if $PROGRAM_NAME==__FILE__
  root,dir,input,out=ARGV
  raise unless Digest::SHA256.file(root+"/db/schema.rb").hexdigest==BlobState::SCHEMA
  BlobState::PINS.each{|p,h|raise unless Digest::SHA256.file(dir+"/"+p).hexdigest==h}
  guard=JSON.parse(File.read(input))
  hold=guard.fetch("hold") | ENV.fetch("HOLD","").split(",")
  sites=guard.fetch("rows").map do |row|
    row.slice("owner","file","span").merge(paths:BlobState.paths(row,hold))
  end
  File.write(out,JSON.pretty_generate({sites:,hold:,pins:BlobState::PINS,schema:BlobState::SCHEMA,
    guard:Digest::SHA256.file(input).hexdigest,verified:false,rename:false,
    assumption:"each origin needs independent evidence; unknown remains in the join unless covered"}))
end
