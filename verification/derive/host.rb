# frozen_string_literal: true
require_relative "inventory"
require "fileutils"

root,source,out,*lost = ARGV
rows = Inventory.measure(root,source)
Dir.mkdir(out)
dest = "#{out}/sig"
FileUtils.cp_r(source,dest)
changes = []
# API premises. A host must have the matching generated mixin and source
# registration. Restrict the capability to the operation actually used.
rules = [
  ["Array","include",/\Ajoin\("[^"]*"\)\z/,"def join: (::String) -> ::String"],
  ["ActiveModel::Errors","include",/\Afull_messages\.join\("[^"]*"\)\z/,"def full_messages: () -> ::Array[::String]"],
  ["ActiveModel::Errors","extend",/\Anew\(\w+\)\z/,"def new: (::ActiveRecord::Base) -> ::ActiveModel::Errors"]
]
rows.each do |r|
  next unless r[:file] && r[:body]
  owner = r[:key].first
  code = File.read("#{root}/#{r[:path]}")
  rules.each do |host,kind,pattern,signature|
    next unless r[:body].match?(pattern)
    registration = kind == "extend" ? "singleton_class.prepend" : kind
    next unless code.lines.map(&:strip).include?("#{host}.#{registration} #{owner.delete_prefix("::")}")
    hostfile = "#{source}/" + host.gsub("::","/").gsub(/([a-z])([A-Z])/,'\1_\2').downcase + ".rbs"
    next unless File.readlines(hostfile).map(&:strip).include?("#{kind} #{owner}")
    next if lost.include?(host)
    path = "#{dest}/#{r[:file]}"
    text = File.read(path)
    name = "::_Host" + Digest::SHA256.hexdigest([owner,signature].to_json)[0,12]
    raise owner unless text.sub!("module #{owner}\n","module #{owner} : #{name}\n")
    text << "\ninterface #{name}\n  #{signature}\nend\n"
    RBS::Parser.parse_signature(text)
    File.write(path,text)
    changes << {owner:owner,source:r[:sha],host:host,kind:kind,required:signature,
      registration:Digest::SHA256.file(hostfile).hexdigest}
  end
end
File.write("#{out}/hosts.json",JSON.pretty_generate({changes:changes,verified:false,lost:lost,
  requires:["all receiving hosts implement listed operations","stable include and prepend lookup",
    "standard Rails errors","unmodified Array join"],revoke:"regenerate on source, API or registration changes"}))
puts changes.size
