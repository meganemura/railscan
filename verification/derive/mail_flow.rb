# frozen_string_literal: true
require_relative "bridge133"
require "open3"
root,prior,out,*cut = ARGV
def pinned(path,digest)
  raw = File.binread(path)
  raise path unless Digest::SHA256.hexdigest(raw) == digest
  raw
end
ledger = JSON.parse(pinned("#{prior}/actual.json","6ce0fd38e106fb641fe80e4e59c27b88e6ce771a409fb4581b1725d930952d48"))
base = pinned("#{prior}/candidate.rbs","a515e5fc376fca4bbd5498ead279b0a71c8bcc810169f9610e13abc964f9e889")
form = pinned("#{root}/app/views/users/show.html.erb","c54b6d339a168975a672e362ac3668aac8518dea67622c0184fa7028eaf1cc0d")
schema = pinned("#{root}/db/schema.rb","4b7a50b5b1f216a145c273d7cbf39af39633a731f27b4f11c92ec525d1791b10")
raise unless form.include?("form_with url: user_ban_path") && form.include?("f.text_field :reason")
raise unless schema.include?('add_foreign_key "messages", "users", column: "recipient_user_id"')
rows = Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } } == ledger.map(&:first)
def fact(ty,*deps)
  raise unless ty&.start_with?("::")
  {ty:ty,deps:deps}
end
# The application-specific paths are premises. In particular a text field
# alone cannot restrict the HTTP domain. Default to unrestricted requests.
sources = Hash.new { |h,k| h[k] = [] }
jobs = {"::NotifyCommentJob"=>401,"::NotifyMessageJob"=>414,"::NotifyModMailMessageJob"=>418}
rows.each do |r|
  r[:node].breadth_first_search do |n|
    if Prism::CallNode === n && Prism::ConstantReadNode === n.receiver && n.receiver.name.to_s.end_with?("Mailer")
      raise if n.block || n.safe_navigation?
      owner = r[:key].first
      args = n.arguments.arguments.map.with_index do |arg,i|
        if Prism::SelfNode === arg
          raise unless r[:key][1] == "instance"
          fact(owner,"self")
        elsif i == 0 && jobs.key?(owner)
          idx = jobs.fetch(owner)
          raise unless arg.slice == r[:params].first
          fact(ledger.fetch(idx).last,"job#{idx}","helper_forward","yield")
        else
          case [owner,arg.slice]
          when ["::NotifyCommentJob","u"]
            fact("::User","recipient_collection","yield")
          when ["::NotifyMessageJob","message.recipient"]
            fact("::User","recipient_fk","association","stable_reader")
          when ["::NotifyModMailMessageJob","recipient"]
            fact("::User","recipient_collection","association","helper_forward")
          when ["::User","ip"] then fact("::String","request_remote_ip","reset_path")
          when ["::User","banner"] then fact("::User","admin_guard","ban_path")
          when ["::User","reason"] then fact("::String","form_only","ban_path")
          else raise n.slice
          end
        end
      end
      key = ["::#{n.receiver.name}","instance",n.name.to_s]
      sources[key] << {caller:r[:key],site:[r[:path],r[:sha],n.location.start_offset,n.location.end_offset],
        source:n.slice,args:args,proxy:"::ActionMailer::MessageDelivery"}
    end
    false
  end
end
plans = rows.filter_map do |r|
  next unless r[:path].start_with?("app/mailers/") && sources.key?(r[:key])
  calls = sources.delete(r[:key])
  raise unless r[:signature].all? { _1.first == "req" } && calls.all? { _1[:args].size == r[:params].size }
  body = r[:node].body
  last = body.body.last
  raise unless Prism::CallNode === last && !last.receiver && last.name == :mail && last.arguments
  raise if body.breadth_first_search { Prism::ReturnNode === _1 || Prism::EnsureNode === _1 }
  {key:r[:key],sites:calls,calls:calls.map { _1[:args] },exits:["mail"],source:r[:node].slice,
   slots:r[:slots].map { _1[:index] }}
end
raise unless sources.empty? && plans.size == 8
cut << "form_only" unless ENV["FORM_ONLY"] == "1"
Dir.mkdir(out)
input = "#{out}/mail.json"
File.write(input,JSON.pretty_generate(plans))
rule = "#{__dir__}/MailFlow.lean"
log,ok = Open3.capture2("lean","--run",rule,input,*cut)
raise log unless ok.success?
types = JSON.parse(log.lines.last)
raise unless types.size == plans.size
fragment = +""
plans.zip(types).each do |p,ts|
  raise unless ts.size == p[:slots].size
  p[:slots].zip(ts).each do |i,t|
    raise if ledger[i].last
    ledger[i][1] = t
  end
  next unless ts.all?
  name,_,method = p[:key]
  decl = "class #{name}\n  def #{method}: (#{ts[0...-1].join(", ")}) -> #{ts.last}\nend\n"
  d = RBS::Parser.parse_signature(decl).last.first
  m = d.members.first
  f = m.overloads.first.method_type.type
  raise unless [d.name.to_s,m.kind.to_s,m.name.to_s] == p[:key] &&
    f.required_positionals.map { _1.type.to_s }+[f.return_type.to_s] == ts
  fragment << decl
end
text = base+fragment
RBS::Parser.parse_signature(text)
stats = rows.map do |r|
  n = r[:slots].count { ledger[_1[:index]].last }
  n.zero? ? :none : n == r[:slots].size ? :full : :partial
end.tally
stats.merge!(derived:ledger.count(&:last),total:ledger.size,verified:[])
File.write("#{out}/actual.json",JSON.generate(ledger))
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/mail_report.json",JSON.pretty_generate({stats:stats,cut:cut,checker:Bridge133.sha(rule),audit:log}))
p stats
