require "json"
require_relative "inputs238"
root=ARGV.fetch(0)
sources,files,_,pins=Inputs238.read(root,"verify230")
held=ENV.fetch("HOLD","").split(",")
s=File.read("tmp/pre252.rbs")
groups={
  "tattle_on_max_depth_limit"=>[[["app/controllers/comments_controller.rb",133],["app/models/comment.rb",139]],
    %w[user_association parent_association stable_parent authentication],{"user"=>"::User?","parent_comment"=>"::Comment"}],
  "tattle_on_invited"=>[[["app/controllers/signup_controller.rb",26]],
    %w[session_user flash_preserves_user],{"redeemer"=>"::User"}],
  "record_reparent!"=>[[["app/controllers/mod/reparents_controller.rb",16]],
    %w[authentication load_user transaction_context],{"reparent_user"=>"::User","mod"=>"::User"}]
}
proof=groups.map do |name,(expected,deps,params)|
  sites=files.flat_map do |file|
    Array(file["calls"]).filter_map do |c|
      next unless c["method_name"]==name
      abort name unless c["kind"]=="typed" && c["method_decls"]==["::ModNote.#{name}"]
      [file["path"],c.dig("start","line")]
    end
  end
  abort name unless sites.sort==expected.sort
  deps+=["closed_entries","forwarding_closed","stable_lookup",name]
  active=!held.intersect?(deps)
  old=s.lines.grep(/^  def self\.#{Regexp.escape(name)}:/)
  abort unless old.one?
  updated=old.first.dup
  params.each{|param,type|abort unless updated.sub!("untyped #{param}",type+" "+param)}
  params.each_key { |param| updated.sub!(params[param]+" "+param,"untyped "+param) if held.include?(name+"."+param) }
  s.sub!(old.first,updated) if active
  {name:,sites:,params:,deps:,active:,held:,updated:}
end
File.write("#{root}/sig/sigfactory/mod_note.rbs",s)
File.write("#{root}/entry253-proof.json",JSON.pretty_generate({pins:,proof:}))
