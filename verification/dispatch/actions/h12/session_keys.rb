require "digest"
require "prism"
require "json"
out,base=ARGV
held=ENV.fetch("HOLD","").split(",")
pins={}
writers=Hash.new{|h,k|h[k]=[]}
Dir["#{out}/app/**/*.rb"].sort.each do |path|
  src=File.read(path)
  pins[path]=Digest::SHA256.hexdigest(src)
  Prism.parse(src).value.breadth_first_search do |n|
    if Prism::CallNode===n && n.receiver&.slice=="session" && n.name==:[]=
      key,v=n.arguments.arguments
      raise unless Prism::SymbolNode===key && v
      type,dep=case v.slice
      when "Time.now.to_i" then %w[::Integer time]
      when "SecureRandom.hex" then %w[::String hex]
      when "ROTP::Base32.random" then %w[::String base32]
      when "request.original_fullpath" then %w[::String original_path]
      when /\A@?\w+\.session_token\z/ then %w[::String user_field]
      end
      writers[key.unescaped]<<[path,n.location.start_offset,v.slice,type,dep]
    end
    false
  end
end
raise unless writers.size==8 && writers.values.sum(&:size)==13
rows=writers.map do |key,sites|
  types=sites.map{|s|s[3]}.uniq
  needs=%W[closed_#{key} standard_store clean_history codec no_alias]+sites.map(&:last).uniq
  active=types.one? && !!types.first && (held & needs).empty?
  {key:,sites:,type:types.first,needs:,active:}
end
owners={"dispatch"=>"action_dispatch/request/session.rbs","rack"=>"rack/session/abstract/session_hash.rbs"}
owners.each do |owner,path|
  sig=File.read("#{base}/#{File.basename(path)}")
  unless held.include?(owner)
    ["`[]`","delete"].each do |name|
      raise unless sig.sub!(/^  def #{Regexp.escape(name)}: (.*)$/) {
        original=$1
        alternatives=rows.select{|r|r[:active]}.map{|r|"(:#{r[:key]}) -> #{r[:type]}?"}
        "  def #{name}: "+(alternatives+[original]).join(" | ")
      }
    end
  end
  File.write("#{out}/sig/sigfactory/#{path}",sig)
end
File.write("#{out}/session-flow.json",JSON.pretty_generate({pins:,held:,rows:,owners:,verified:false}))
