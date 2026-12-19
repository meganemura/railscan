require "digest"
require "prism"
require "json"
root = ARGV.fetch(0)
held = ENV.fetch("HOLD","").split(",")
cases = [
  ["messages","0177eef0abefa6f61a6e6f314484ff3e6ac4da4a2b5e70b34d88c9fdec2d7a83",:find_message,:@message,"::Message",[163]],
  ["users","612f45a8c4c3ac719914f94f3a73189347e0418331ef16fe624cdc234ae92f65",:load_showing_user,:@showing_user,"::User",[188,189]]
]
proof = []
records = cases.map do |key,pin,guard,ivar,owner,local|
  path = "app/controllers/#{key}_controller.rb"
  src = File.read("#{root}/#{path}")
  raise unless Digest::SHA256.hexdigest(src)==pin
  type = File.read("#{root}/sig/sigfactory/#{key}_controller.rbs")
  raise unless type.lines.include?("  #{ivar}: #{owner} | nil\n")
  body = Prism.parse(src).value.statements.body.first.body.body
  cb = body.grep(Prism::CallNode).find { |n| n.name==:before_action && n.arguments.arguments.first.slice==":#{guard}" }
  only = cb.arguments.arguments.last.elements.first.value.elements.map { |n| n.unescaped.to_sym }
  lines = []
  body.grep(Prism::DefNode).each do |n|
    next unless only.include?(n.name) || n.name==guard
    n.body.breadth_first_search do |read|
      next false unless Prism::InstanceVariableReadNode === read && read.name==ivar
      deps = [guard.to_s,"stable_lookup","no_write_#{n.name}"]
      if n.name==guard
        next false unless local.include?(read.location.start_line)
      else
        deps += ["callback_order","performed_halts","closed_#{n.name}"]
      end
      offset = read.location.start_offset
      ok = !held.intersect?(deps)
      proof << {path:,pin:,guard:,only:,owner:,offset:,deps:,ok:}
      lines << "#{offset}\t#{ivar}\tnonnull:#{owner}" if ok
      false
    end
  end
  if key=="messages"
    offset = src.byteindex("@message.author.username")
    deps = %w[find_message stable_lookup no_write_show callback_order performed_halts closed_show stable_author]
    ok = !held.intersect?(deps)
    proof << {path:,pin:,guard:"author truthy",offset:,deps:,ok:}
    lines << "#{offset}\t@message.author\tnonnull:::Message" if ok
  end
  [path,*lines].join("\n")+"\n\n"+src
end
File.write("#{root}/action109-proof.json",JSON.pretty_generate(proof))
File.write("#{root}/action.tsv",records.join("\0"))
File.write("#{root}/preaction.tsv",File.read("tmp/pre-action109.tsv"))
ARGV.replace([root,"preaction","action"])
load File.join(__dir__,"merge_sites.rb")
regexp = File.read("tmp/pre-regexp111.rbs")
unless held.include?("regexp_nil")
  regexp.sub!("class ::Regexp\n","class ::Regexp\n  def match?: (::String?) -> bool\n            | ...\n") or raise
end
File.write("#{root}/sig/sigfactory/regexp.rbs",regexp)
